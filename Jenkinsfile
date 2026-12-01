pipeline {
    agent any

    environment {
        AWS_REGION       = 'ap-south-1'
        AWS_ACCOUNT_ID   = '658469473117'
        ECR_REPOSITORY   = 'complaintbox'
        ECR_REGISTRY     = '658469473117.dkr.ecr.ap-south-1.amazonaws.com'
        IMAGE_NAME       = '658469473117.dkr.ecr.ap-south-1.amazonaws.com/complaintbox'
        EKS_CLUSTER      = 'complaintbox-eks'
        IMAGE_TAG        = "build-${BUILD_NUMBER}"
        IMAGE_URI        = "${IMAGE_NAME}:build-${BUILD_NUMBER}"
    }

    stages {

        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Semgrep SAST') {
            steps {
                sh '''
                    echo "Running Semgrep SAST scan..."

                    docker run --rm \
                        -v "$WORKSPACE:/src" \
                        -w /src \
                        semgrep/semgrep \
                        semgrep scan \
                        --config auto \
                        --json \
                        --output semgrep-report.json \
                        .
                '''
            }
        }

        stage('Trivy Filesystem and Dependency Scan') {
            steps {
                sh '''
                    echo "Running Trivy filesystem and dependency scan..."

                    docker run --rm \
                        -v "$WORKSPACE:/work" \
                        -w /work \
                        aquasec/trivy:latest \
                        fs \
                        --scanners vuln,misconfig,secret \
                        --format json \
                        --output trivy-fs-report.json \
                        --exit-code 0 \
                        .
                '''
            }
        }

        stage('Docker Build') {
            steps {
                sh '''
                    echo "Building ComplaintBox Docker image..."

                    docker build \
                        -t "$IMAGE_URI" \
                        .
                '''
            }
        }

        stage('Trivy Image Scan') {
            steps {
                sh '''
                    echo "Running Trivy image scan..."

                    docker run --rm \
                        -v /var/run/docker.sock:/var/run/docker.sock \
                        -v "$WORKSPACE:/work" \
                        -w /work \
                        aquasec/trivy:latest \
                        image \
                        --format json \
                        --output trivy-image-report.json \
                        --exit-code 0 \
                        "$IMAGE_URI"
                '''
            }
        }

        stage('Push Image to ECR') {
            steps {
                sh '''
                    echo "Logging in to Amazon ECR..."

                    aws ecr get-login-password \
                        --region "$AWS_REGION" \
                    | docker login \
                        --username AWS \
                        --password-stdin "$ECR_REGISTRY"

                    echo "Pushing image to ECR..."

                    docker push "$IMAGE_URI"
                '''
            }
        }

        stage('Configure EKS Access') {
            steps {
                sh '''
                    echo "Configuring EKS access..."

                    aws eks update-kubeconfig \
                        --region "$AWS_REGION" \
                        --name "$EKS_CLUSTER"

                    kubectl get nodes
                '''
            }
        }

        stage('Install Argo CD') {
            steps {
                sh '''
                    echo "Installing Argo CD..."

                    kubectl create namespace argocd \
                        --dry-run=client \
                        -o yaml | kubectl apply -f -

                    kubectl apply --server-side --force-conflicts \
                        -n argocd \
                        -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml

                    echo "Waiting for Argo CD server..."

                    kubectl rollout status deployment/argocd-server \
                        -n argocd \
                        --timeout=300s
                '''
            }
        }

        stage('GitOps Image Update') {
            steps {
                withCredentials([
                    usernamePassword(
                        credentialsId: 'github-credentials',
                        usernameVariable: 'GIT_USERNAME',
                        passwordVariable: 'GIT_PASSWORD'
                    )
                ]) {
                    sh '''
                        set -e

                        echo "Updating Kubernetes deployment manifest..."

                        sed -i -E \
                            "s#(image: .*amazonaws.com/complaintbox:).*#\\1${IMAGE_TAG}#" \
                            k8s/deployment.yaml

                        git config user.name "Jenkins"
                        git config user.email "jenkins@example.com"

                        git add k8s/deployment.yaml

                        if ! git diff --cached --quiet; then
                            git commit -m "Update ComplaintBox image to ${IMAGE_TAG}"

                            cat > "$WORKSPACE/git-askpass.sh" <<'EOF'
#!/bin/sh
case "$1" in
    *Username*) echo "$GIT_USERNAME" ;;
    *Password*) echo "$GIT_PASSWORD" ;;
    *) exit 1 ;;
esac
EOF

                            chmod 700 "$WORKSPACE/git-askpass.sh"

                            export GIT_ASKPASS="$WORKSPACE/git-askpass.sh"
                            export GIT_TERMINAL_PROMPT=0

                            git push origin HEAD:main

                            rm -f "$WORKSPACE/git-askpass.sh"
                        else
                            echo "No manifest changes detected."
                        fi
                    '''
                }
            }
        }

        stage('Wait for Argo CD Deployment') {
            steps {
                sh '''
                    echo "Waiting for ComplaintBox deployment..."

                    kubectl rollout status deployment/complaintbox \
                        -n complaintbox \
                        --timeout=300s

                    kubectl get pods -n complaintbox

                    kubectl get svc -n complaintbox
                '''
            }
        }

        stage('OWASP ZAP DAST') {
            steps {
                sh '''
                    set -e

                    echo "Waiting for ComplaintBox deployment..."

                    kubectl rollout status deployment/complaintbox \
                        -n complaintbox \
                        --timeout=180s

                    kubectl wait \
                        --for=condition=Ready \
                        pod \
                        -l app=complaintbox \
                        -n complaintbox \
                        --timeout=120s

                    echo "Preparing ZAP report directory..."

                    mkdir -p "$WORKSPACE/zap-reports"
                    chmod 777 "$WORKSPACE/zap-reports"

                    echo "Starting application port-forward..."

                    kubectl port-forward \
                        -n complaintbox \
                        svc/complaintbox-service \
                        8000:80 \
                        > /tmp/complaintbox-port-forward.log 2>&1 &

                    PORT_FORWARD_PID=$!

                    trap 'kill $PORT_FORWARD_PID 2>/dev/null || true' EXIT

                    echo "Waiting for application HTTP response..."

                    APP_READY=0

                    for i in $(seq 1 30); do
                        if curl -fsS http://127.0.0.1:8000/ >/dev/null 2>&1; then
                            APP_READY=1
                            break
                        fi

                        sleep 2
                    done

                    if [ "$APP_READY" -ne 1 ]; then
                        echo "Application is not reachable."

                        cat /tmp/complaintbox-port-forward.log

                        exit 1
                    fi

                    echo "Application is reachable."
                    echo "Starting OWASP ZAP scan..."

                    set +e

                    docker run --rm \
                        --network host \
                        -v "$WORKSPACE/zap-reports:/zap/wrk:rw" \
                        ghcr.io/zaproxy/zaproxy:stable \
                        zap-baseline.py \
                        -t http://127.0.0.1:8000 \
                        -I \
                        -r zap-report.html \
                        -J zap-report.json \
                        -w zap-report.md

                    ZAP_EXIT=$?

                    set -e

                    if [ ! -f "$WORKSPACE/zap-reports/zap-report.html" ]; then
                        echo "ZAP HTML report was not generated."
                        exit 1
                    fi

                    echo "ZAP scan completed."
                    echo "ZAP exit code: $ZAP_EXIT"

                    exit "$ZAP_EXIT"
                '''
            }
        }
    }

    post {
        always {
            archiveArtifacts artifacts: '''
                semgrep-report.json,
                trivy-fs-report.json,
                trivy-image-report.json,
                zap-reports/*
            ''',
            allowEmptyArchive: true

            echo 'Pipeline execution completed. Security reports archived.'
        }

        success {
            echo 'ComplaintBox DevSecOps pipeline completed successfully.'
        }

        failure {
            echo 'ComplaintBox DevSecOps pipeline failed. Check the failed stage and console output.'
        }
    }
}