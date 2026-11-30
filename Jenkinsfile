pipeline {
    agent any

    options {
        timestamps()
        skipDefaultCheckout(true)
        disableConcurrentBuilds()
        timeout(time: 45, unit: 'MINUTES')
    }

    environment {
        AWS_REGION = 'ap-south-1'
        AWS_ACCOUNT_ID = '658469473117'
        ECR_REPOSITORY = 'complaintbox'
        ECR_REGISTRY = '658469473117.dkr.ecr.ap-south-1.amazonaws.com'
        IMAGE_NAME = '658469473117.dkr.ecr.ap-south-1.amazonaws.com/complaintbox'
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

        stage('Trivy Filesystem Scan') {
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

        stage('Push to AWS ECR') {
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
    }

    post {
        always {
            archiveArtifacts(
                artifacts: 'semgrep-report.json,trivy-fs-report.json,trivy-image-report.json',
                allowEmptyArchive: true,
                fingerprint: true
            )

            echo 'Pipeline execution completed. Check archived security reports.'
        }

        success {
            echo 'ComplaintBox CI pipeline completed successfully.'
        }

        failure {
            echo 'ComplaintBox pipeline failed. Inspect the failed stage in Jenkins.'
        }
    }
}