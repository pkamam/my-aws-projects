
pipeline {
    agent any

    environment {
        AWS_DEFAULT_REGION = 'us-east-1'
        TF_DIR              = 'terraform'
        TF_IN_AUTOMATION    = 'true'
        TF_VERSION          = '1.14.3'
    }

    options {
        timestamps()
        disableConcurrentBuilds()
    }

    stages {

        // 1. Clone Git repository
        stage('Git Checkout') {
            steps {
                git branch: 'main',
                    credentialsId: 'github-ssh-key',
                    url: 'git@github.com:pkamam/my-aws-projects.git'
            }
        }

        // 2. Install Terraform
        stage('Terraform Installation') {
            steps {
                sh '''
                    set -e

                    if command -v terraform >/dev/null 2>&1; then
                        echo "Terraform is already installed"
                        terraform --version
                    else
                        echo "Installing Terraform ${TF_VERSION}"

                        sudo apt-get update
                        sudo apt-get install -y wget unzip

                        wget -q \
                          https://releases.hashicorp.com/terraform/${TF_VERSION}/terraform_${TF_VERSION}_linux_amd64.zip \
                          -O /tmp/terraform.zip

                        unzip -o /tmp/terraform.zip -d /tmp

                        sudo install -m 0755 \
                          /tmp/terraform /usr/local/bin/terraform

                        rm -f /tmp/terraform.zip /tmp/terraform

                        terraform --version
                    fi
                '''
            }
        }

        // 3. Check Terraform and AWS CLI
        stage('Prerequisite Check') {
            steps {
                sh '''
                    git --version
                    terraform --version
                    aws --version
                    aws sts get-caller-identity
                '''
            }
        }

        // 4. Initialize Terraform
        stage('Terraform Init') {
            steps {
                dir("${TF_DIR}") {
                    sh 'terraform init -input=false'
                }
            }
        }

        // 5. Check Terraform formatting
        stage('Terraform Format') {
            steps {
                dir("${TF_DIR}") {
                    sh 'terraform fmt -check -recursive'
                }
            }
        }

        // 6. Validate Terraform files
        stage('Terraform Validate') {
            steps {
                dir("${TF_DIR}") {
                    sh 'terraform validate'
                }
            }
        }

        // 7. Check Terraform providers
        stage('Terraform Providers') {
            steps {
                dir("${TF_DIR}") {
                    sh 'terraform providers'
                }
            }
        }

        // 8. Generate Terraform plan
        stage('Terraform Plan') {
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        terraform plan \
                            -input=false \
                            -out=tfplan
                    '''
                }
            }
        }

        // 9. Display Terraform plan
        stage('Terraform Show') {
            steps {
                dir("${TF_DIR}") {
                    sh 'terraform show tfplan'
                }
            }
        }

        // 10. Manual approval
        stage('Manual Approval') {
            steps {
                timeout(time: 15, unit: 'MINUTES') {
                    input message: 'Approve AWS resource creation?',
                          ok: 'Proceed'
                }
            }
        }

        // 11. Apply Terraform configuration
        stage('Terraform Apply') {
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        terraform apply \
                            -input=false \
                            -auto-approve tfplan
                    '''
                }
            }
        }

        // 12. Verify Terraform state
        stage('Terraform State List') {
            steps {
                dir("${TF_DIR}") {
                    sh 'terraform state list'
                }
            }
        }

        // 13. Display Terraform outputs
        stage('Terraform Output') {
            steps {
                dir("${TF_DIR}") {
                    sh 'terraform output'
                }
            }
        }
    }

    post {
        success {
            echo 'Terraform provisioning successful!'
        }

        failure {
            echo 'Terraform pipeline failed!'
        }

        always {
            echo 'Pipeline execution completed.'
        }
    }
}
