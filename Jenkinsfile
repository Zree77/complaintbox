pipeline {
    agent any

    options {
        timestamps()
        skipDefaultCheckout(true)
        disableConcurrentBuilds()
        timeout(time: 90, unit: 'MINUTES')
    }

    parameters {
        booleanParam(
            name: 'PROVISION_INFRA',
            defaultValue: false,
            description: 'Provision or update the ComplaintBox EKS infrastructure using Terraform'
        )

        string(
            name: 'K8S_API_ALLOWED_CIDRS',
            defaultValue: '103.66.76.71/32,13.235.48.254/32',
            description: 'Comma-separated IP CIDRs allowed to access the EKS API'
        )
    }

    environment {
        AWS_REGION       = 'ap-south-1'
        AWS_ACCOUNT_ID   = '658469473117'
        ECR_REPOSITORY   = 'complaintbox'
        ECR_REGISTRY     = '658469473117.dkr.ecr.ap-south-1.amazonaws.com'
        IMAGE_NAME       = '658469473117.dkr.ecr.ap-south-1.amazonaws.com/complaintbox'
        EKS_CLUSTER      = 'complaintbox-eks'
        TERRAFORM_ROLE   = 'arn:aws:iam::658469473117:role/ComplaintBox-Terraform-Role'
        TERRAFORM_STATE  = '/var/lib/jenkins/terraform/complaintbox'
    }

    stages {

        stage('Checkout') {
            steps {
                checkout scm
                sh 'echo "Source code checked out successfully."'
            }
        }

        stage('Semgrep SAST') {
            steps {
                sh '''
                    docker run --rm \
                    -v "$WORKSPACE:/src" \
                    -w /src \
                    semgrep/semgrep \
                    semgrep scan --config auto \
                    --json --output semgrep-report.json .
                '''
            }
        }

        stage('Trivy Filesystem and Dependency Scan') {
            steps {
                sh '''
                    docker run --rm \
                    -v "$WORKSPACE:/project" \
                    aquasec/trivy:latest \
                    fs --scanners vuln,misconfig,secret \
                    --format json \
                    --output /project/trivy-fs-report.json \
                    /project
                '''
            }
        }

        stage('Docker Build') {
            steps {
                script {
                    env.IMAGE_TAG = "build-${BUILD_NUMBER}"
                }

                sh '''
                    docker build \
                    -t ${IMAGE_NAME}:${IMAGE_TAG} \
                    -t ${IMAGE_NAME}:latest .
                '''
            }
        }

        stage('Trivy Image Scan') {
            steps {
                sh '''
                    docker run --rm \
                    -v /var/run/docker.sock:/var/run/docker.sock \
                    -v "$WORKSPACE:/reports" \
                    aquasec/trivy:latest \
                    image --scanners vuln,misconfig,secret \
                    --format json \
                    --output /reports/trivy-image-report.json \
                    ${IMAGE_NAME}:${IMAGE_TAG}
                '''
            }
        }

        stage('Push Image to ECR') {
            steps {
                sh '''
                    aws ecr get-login-password \
                    --region ${AWS_REGION} | \
                    docker login \
                    --username AWS \
                    --password-stdin ${ECR_REGISTRY}

                    docker push ${IMAGE_NAME}:${IMAGE_TAG}
                    docker push ${IMAGE_NAME}:latest
                '''
            }
        }

        stage('Terraform Provisioning') {
            when {
                expression {
                    return params.PROVISION_INFRA
                }
            }

            steps {
                input message: 'Proceed with Terraform provisioning of ComplaintBox AWS infrastructure?', ok: 'Apply Infrastructure'

                script {
                    def credentials = sh(
                        script: """
                            aws sts assume-role \
                            --role-arn ${TERRAFORM_ROLE} \
                            --role-session-name ComplaintBoxTerraform \
                            --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' \
                            --output text
                        """,
                        returnStdout: true
                    ).trim().split()

                    def cidrs = params.K8S_API_ALLOWED_CIDRS
                        .split(',')
                        .collect { it.trim() }
                        .findAll { it }

                    def cidrJson = groovy.json.JsonOutput.toJson(cidrs)

                    withEnv([
                        "AWS_ACCESS_KEY_ID=${credentials[0]}",
                        "AWS_SECRET_ACCESS_KEY=${credentials[1]}",
                        "AWS_SESSION_TOKEN=${credentials[2]}",
                        "TF_VAR_cluster_endpoint_public_access_cidrs=${cidrJson}"
                    ]) {
                        sh '''
                            set +x

                            mkdir -p "$TERRAFORM_STATE"

                            docker run --rm \
                            -e AWS_ACCESS_KEY_ID \
                            -e AWS_SECRET_ACCESS_KEY \
                            -e AWS_SESSION_TOKEN \
                            -e AWS_REGION \
                            -e TF_VAR_cluster_endpoint_public_access_cidrs \
                            -v "$WORKSPACE/terraform:/work" \
                            -v "$TERRAFORM_STATE:/state" \
                            -w /work \
                            hashicorp/terraform:1.17.2 \
                            init \
                            -backend-config="path=/state/terraform.tfstate"

                            docker run --rm \
                            -e AWS_ACCESS_KEY_ID \
                            -e AWS_SECRET_ACCESS_KEY \
                            -e AWS_SESSION_TOKEN \
                            -e AWS_REGION \
                            -e TF_VAR_cluster_endpoint_public_access_cidrs \
                            -v "$WORKSPACE/terraform:/work" \
                            -v "$TERRAFORM_STATE:/state" \
                            -w /work \
                            hashicorp/terraform:1.17.2 \
                            validate

                            docker run --rm \
                            -e AWS_ACCESS_KEY_ID \
                            -e AWS_SECRET_ACCESS_KEY \
                            -e AWS_SESSION_TOKEN \
                            -e AWS_REGION \
                            -e TF_VAR_cluster_endpoint_public_access_cidrs \
                            -v "$WORKSPACE/terraform:/work" \
                            -v "$TERRAFORM_STATE:/state" \
                            -w /work \
                            hashicorp/terraform:1.17.2 \
                            plan -out=/state/complaintbox.tfplan

                            docker run --rm \
                            -e AWS_ACCESS_KEY_ID \
                            -e AWS_SECRET_ACCESS_KEY \
                            -e AWS_SESSION_TOKEN \
                            -e AWS_REGION \
                            -e TF_VAR_cluster_endpoint_public_access_cidrs \
                            -v "$WORKSPACE/terraform:/work" \
                            -v "$TERRAFORM_STATE:/state" \
                            -w /work \
                            hashicorp/terraform:1.17.2 \
                            apply -auto-approve /state/complaintbox.tfplan
                        '''
                    }
                }
            }
        }

        stage('Configure EKS Access') {
            steps {
                sh '''
                    aws eks update-kubeconfig \
                    --region ${AWS_REGION} \
                    --name ${EKS_CLUSTER}

                    kubectl get nodes
                '''
            }
        }

        stage('Install Argo CD') {
            steps {
                sh '''
                    kubectl create namespace argocd \
                    --dry-run=client -o yaml | kubectl apply -f -

                    kubectl apply -n argocd \
                    -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml

                    kubectl rollout status deployment/argocd-server \
                    -n argocd --timeout=600s

                    kubectl rollout status deployment/argocd-repo-server \
                    -n argocd --timeout=600s

                    kubectl apply -f argocd/complaintbox-application.yaml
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
                        set +x

                        sed -i -E \
                        "s|(image: .*complaintbox:).*|\\1${IMAGE_TAG}|" \
                        k8s/deployment.yaml

                        git config user.name "Jenkins"
                        git config user.email "jenkins@localhost"

                        git add k8s/deployment.yaml

                        if ! git diff --cached --quiet; then
                            git commit -m "GitOps: update ComplaintBox image to ${IMAGE_TAG} [skip ci]"

                            cat > /tmp/complaintbox-git-askpass <<'EOF'
#!/bin/sh
case "$1" in
    *Username*) echo "$GIT_USERNAME" ;;
    *) echo "$GIT_PASSWORD" ;;
esac
EOF

                            chmod 700 /tmp/complaintbox-git-askpass

                            GIT_ASKPASS=/tmp/complaintbox-git-askpass \
                            GIT_TERMINAL_PROMPT=0 \
                            git push origin HEAD:main

                            rm -f /tmp/complaintbox-git-askpass
                        fi
                    '''
                }
            }
        }

        stage('Wait for Argo CD Deployment') {
            steps {
                sh '''
                    kubectl rollout status deployment/complaintbox \
                    -n complaintbox --timeout=600s

                    kubectl get pods -n complaintbox
                    kubectl get application complaintbox -n argocd
                '''
            }
        }

        stage('OWASP ZAP DAST') {
            steps {
                sh '''
                    set +e

                    kubectl port-forward \
                    -n complaintbox \
                    svc/complaintbox-service \
                    8000:80 \
                    > /tmp/complaintbox-port-forward.log 2>&1 &

                    PORT_FORWARD_PID=$!

                    trap 'kill $PORT_FORWARD_PID 2>/dev/null' EXIT

                    for i in $(seq 1 30); do
                        if bash -c '</dev/tcp/127.0.0.1/8000' 2>/dev/null; then
                            break
                        fi
                        sleep 2
                    done

                    mkdir -p zap-reports

                    docker run --rm \
                    --network host \
                    -v "$WORKSPACE/zap-reports:/zap/wrk:rw" \
                    ghcr.io/zaproxy/zaproxy:stable \
                    zap-baseline.py \
                    -t http://127.0.0.1:8000 \
                    -r zap-report.html \
                    -J zap-report.json \
                    -w zap-report.md

                    ZAP_EXIT=$?

                    if [ ! -f zap-reports/zap-report.html ]; then
                        echo "ZAP report was not generated."
                        exit 1
                    fi

                    exit $ZAP_EXIT
                '''
            }
        }
    }

    post {
        always {
            archiveArtifacts(
                artifacts: 'semgrep-report.json,trivy-fs-report.json,trivy-image-report.json,zap-reports/*',
                allowEmptyArchive: true,
                fingerprint: true
            )

            echo 'Security scan reports archived.'
        }

        success {
            echo 'ComplaintBox DevSecOps pipeline completed successfully.'
        }

        failure {
            echo 'Pipeline failed. Inspect the failed stage and console output.'
        }
    }
}