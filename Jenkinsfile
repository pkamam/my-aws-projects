
pipeline {
    agent any

    options {
        timestamps()
        disableConcurrentBuilds()
        skipDefaultCheckout(true)
        timeout(time: 45, unit: 'MINUTES')
    }

    environment {
        GIT_URL = 'git@github.com:pkamam/my-aws-projects.git'
        GIT_BRANCH = 'main'
        GIT_CREDENTIALS = 'github-ssh-key'

        AWS_DEFAULT_REGION = 'us-east-1'

        TF_DIR = '.'
        TF_IN_AUTOMATION = 'true'

        INFRA_ACTION = 'UNKNOWN'
    }

    stages {

        // 1. Git checkout
        stage('Git Checkout') {
            steps {
                git branch: "${GIT_BRANCH}",
                    credentialsId: "${GIT_CREDENTIALS}",
                    url: "${GIT_URL}"
            }
        }

        // 2. Check repository
        stage('Repository Check') {
            steps {
                sh '''
                    echo "Current workspace:"
                    pwd

                    echo "Repository files:"
                    ls -la

                    echo "Terraform files:"
                    find . -maxdepth 1 -name "*.tf" -type f
                '''
            }
        }

        // 3. Terraform installation
        stage('Terraform Installation') {
            steps {
                sh '''
                    set -e

                    if ! command -v terraform >/dev/null 2>&1; then
                        echo "Installing Terraform..."

                        sudo yum install -y wget unzip

                        wget -q \
                          https://releases.hashicorp.com/terraform/1.14.3/terraform_1.14.3_linux_amd64.zip \
                          -O /tmp/terraform.zip

                        sudo unzip -o /tmp/terraform.zip -d /usr/local/bin/

                        sudo chmod +x /usr/local/bin/terraform
                    fi

                    terraform --version
                '''
            }
        }

        // 4. Prerequisite verification
        stage('Prerequisite Check') {
            steps {
                sh '''
                    set -e

                    echo "Checking Git..."
                    git --version

                    echo "Checking Terraform..."
                    terraform --version

                    echo "Checking AWS CLI..."
                    aws --version

                    echo "Checking AWS identity..."
                    aws sts get-caller-identity
                '''
            }
        }

        // 5. Terraform initialization
        stage('Terraform Init') {
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        set -e

                        terraform init -input=false

                        echo "Terraform initialization completed."
                    '''
                }
            }
        }

        // 6. Terraform formatting
        stage('Terraform Format') {
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        set -e

                        terraform fmt -check -recursive

                        echo "Terraform formatting successful."
                    '''
                }
            }
        }

        // 7. Terraform validation
        stage('Terraform Validate') {
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        set -e

                        terraform validate

                        echo "Terraform validation successful."
                    '''
                }
            }
        }

        // 8. Terraform plan
        stage('Terraform Plan') {
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        set -e

                        terraform plan \
                            -input=false \
                            -out=tfplan

                        echo "Terraform plan generated."
                    '''
                }
            }
        }

        // 9. Determine infrastructure lifecycle
        stage('Determine Lifecycle') {
            steps {
                dir("${TF_DIR}") {
                    script {

                        def resources = sh(
                            script: '''
                                terraform state list 2>/dev/null || true
                            ''',
                            returnStdout: true
                        ).trim()

                        if (resources) {

                            env.INFRA_ACTION = 'DESTROY'

                            echo "Existing Terraform resources found."
                            echo "Selected action: DESTROY"

                        } else {

                            env.INFRA_ACTION = 'CREATE'

                            echo "No managed Terraform resources found."
                            echo "Selected action: CREATE"
                        }
                    }
                }
            }
        }

        // 10. Manual approval
        stage('Manual Approval') {
            steps {
                script {

                    timeout(time: 15, unit: 'MINUTES') {

                        input(
                            message: """
                            Infrastructure action: ${env.INFRA_ACTION}

                            CREATE: Create AWS infrastructure.

                            DESTROY: Delete Terraform-managed infrastructure.

                            Do you want to continue?
                            """,
                            ok: 'Proceed'
                        )
                    }
                }
            }
        }

        // 11. Create infrastructure
        stage('Terraform Apply') {
            when {
                expression {
                    env.INFRA_ACTION == 'CREATE'
                }
            }

            steps {
                dir("${TF_DIR}") {
                    sh '''
                        set -e

                        terraform apply \
                            -input=false \
                            -auto-approve \
                            tfplan

                        echo "Infrastructure created successfully."
                    '''
                }
            }
        }

        // 12. Destroy infrastructure
        stage('Terraform Destroy') {
            when {
                expression {
                    env.INFRA_ACTION == 'DESTROY'
                }
            }

            steps {
                dir("${TF_DIR}") {
                    sh '''
                        set -e

                        terraform destroy \
                            -input=false \
                            -auto-approve

                        echo "Infrastructure destroyed successfully."
                    '''
                }
            }
        }

        // 13. Display outputs
        stage('Terraform Outputs') {
            when {
                expression {
                    env.INFRA_ACTION == 'CREATE'
                }
            }

            steps {
                dir("${TF_DIR}") {
                    sh '''
                        set -e

                        echo "================================"
                        echo "ALB DNS"
                        echo "================================"

                        terraform output -raw alb_dns_name

                        echo "================================"
                        echo "CloudFront Website URL"
                        echo "================================"

                        terraform output -raw cloudfront_url
                    '''
                }
            }
        }

        // 14. Test ALB
        stage('Check ALB Response') {
            when {
                expression {
                    env.INFRA_ACTION == 'CREATE'
                }
            }

            steps {
                dir("${TF_DIR}") {
                    sh '''
                        set -e

                        ALB_URL=$(terraform output -raw alb_dns_name)

                        echo "Testing ALB..."

                        for i in $(seq 1 20); do

                            HTTP_CODE=$(curl -sS \
                                -o /tmp/alb-response.txt \
                                -w "%{http_code}" \
                                "http://${ALB_URL}/frozenyogurtshop" || true)

                            echo "ALB HTTP status: ${HTTP_CODE}"

                            if [ "$HTTP_CODE" = "200" ]; then
                                echo "ALB response successful."
                                cat /tmp/alb-response.txt
                                exit 0
                            fi

                            sleep 15
                        done

                        echo "ALB health check failed."
                        exit 1
                    '''
                }
            }
        }

        // 15. Test CloudFront
        stage('Check CloudFront Response') {
            when {
                expression {
                    env.INFRA_ACTION == 'CREATE'
                }
            }

            steps {
                dir("${TF_DIR}") {
                    sh '''
                        set -e

                        CF_URL=$(terraform output -raw cloudfront_url)

                        echo "Testing CloudFront..."
                        echo "URL: ${CF_URL}"

                        for i in $(seq 1 20); do

                            HTTP_CODE=$(curl -sS \
                                -o /tmp/cloudfront-response.txt \
                                -w "%{http_code}" \
                                "${CF_URL}/frozenyogurtshop" || true)

                            echo "CloudFront HTTP status: ${HTTP_CODE}"

                            if [ "$HTTP_CODE" = "200" ]; then
                                echo "CloudFront response successful."
                                cat /tmp/cloudfront-response.txt
                                exit 0
                            fi

                            sleep 30
                        done

                        echo "CloudFront response check failed."
                        exit 1
                    '''
                }
            }
        }
    }

    post {

        success {
            echo """
            ====================================
            PIPELINE SUCCESSFUL
            Infrastructure action: ${env.INFRA_ACTION}
            ====================================
            """
        }

        failure {
            echo """
            ====================================
            PIPELINE FAILED
            Infrastructure action: ${env.INFRA_ACTION}
            Check console output for errors.
            ====================================
            """
        }

        always {
            echo "Pipeline execution completed."
        }
    }
}

