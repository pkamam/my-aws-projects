
pipeline {
    agent any

    environment {
        AWS_DEFAULT_REGION = 'us-east-1'
        TF_DIR              = 'terraform'
        TF_IN_AUTOMATION    = 'true'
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

        // 2. Check Terraform and AWS CLI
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

        // 3. Initialize Terraform
        stage('Terraform Init') {
            steps {
                dir("${TF_DIR}") {
                    sh 'terraform init -input=false'
                }
            }
        }

        // 4. Check Terraform formatting
        stage('Terraform Format') {
            steps {
                dir("${TF_DIR}") {
                    sh 'terraform fmt -check -recursive'
                }
            }
        }

        // 5. Validate Terraform files
        stage('Terraform Validate') {
            steps {
                dir("${TF_DIR}") {
                    sh 'terraform validate'
                }
            }
        }

        // 6. Check Terraform providers
        stage('Terraform Providers') {
            steps {
                dir("${TF_DIR}") {
                    sh 'terraform providers'
                }
            }
        }

        // 7. Generate Terraform plan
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

        // 8. Display Terraform plan
        stage('Terraform Show') {
            steps {
                dir("${TF_DIR}") {
                    sh 'terraform show tfplan'
                }
            }
        }

        // 9. Manual approval
        stage('Manual Approval') {
            steps {
                input message: 'Approve AWS resource creation?',
                      ok: 'Proceed'
            }
        }

        // 10. Apply Terraform configuration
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

        // 11. Verify Terraform state
        stage('Terraform State List') {
            steps {
                dir("${TF_DIR}") {
                    sh 'terraform state list'
                }
            }
        }

        // 12. Display Terraform outputs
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
