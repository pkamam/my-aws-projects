
pipeline {
    agent any

    options {
        skipDefaultCheckout(true)
        timestamps()
        disableConcurrentBuilds()
        timeout(time: 60, unit: 'MINUTES')
    }

    parameters {
        choice(
            name: 'ACTION',
            choices: ['CREATE', 'DESTROY'],
            description: 'Choose CREATE to provision infrastructure or DESTROY to remove it.'
        )
    }

    environment {
        REPO_URL       = 'git@github.com:pkamam/my-aws-projects.git'
        BRANCH         = 'main'
        CREDENTIALS_ID = 'github-ssh-key'

        AWS_DEFAULT_REGION = 'us-east-1'
        TF_DIR             = '.'
        TF_IN_AUTOMATION   = 'true'
    }

    stages {

        stage('Git Checkout') {
            steps {
                echo 'Checking out source code from GitHub...'

                checkout([
                    $class: 'GitSCM',
                    branches: [[name: "*/${BRANCH}"]],
                    userRemoteConfigs: [[
                        url: "${REPO_URL}",
                        credentialsId: "${CREDENTIALS_ID}"
                    ]]
                ])

                sh '''
                    echo "Current directory:"
                    pwd

                    echo "Repository files:"
                    ls -la

                    echo "Git commit:"
                    git log -1 --oneline
                '''
            }
        }

        stage('Check Prerequisites') {
            steps {
                sh '''
                    set -e

                    echo "Checking Terraform..."
                    terraform version

                    echo "Checking AWS CLI..."
                    aws --version

                    echo "Checking AWS identity..."
                    aws sts get-caller-identity

                    echo "Checking Terraform files..."
                    test -f main.tf
                    test -f backend.tf

                    echo "Prerequisites check completed."
                '''
            }
        }

        stage('Terraform Init') {
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        terraform init -input=false
                    '''
                }
            }
        }

        stage('Terraform Format Check') {
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        terraform fmt -check -recursive
                    '''
                }
            }
        }

        stage('Terraform Validate') {
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        terraform validate
                    '''
                }
            }
        }

        stage('Terraform Plan') {
            when {
                expression {
                    params.ACTION == 'CREATE'
                }
            }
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

        stage('Manual Approval') {
            steps {
                script {
                    if (params.ACTION == 'CREATE') {
                        input(
                            message: 'You selected CREATE. Review the Terraform plan before approving. Proceed?',
                            ok: 'Approve CREATE'
                        )
                    } else {
                        input(
                            message: 'WARNING: You selected DESTROY. This will remove Terraform-managed infrastructure. Are you absolutely sure?',
                            ok: 'Approve DESTROY'
                        )
                    }
                }
            }
        }

        stage('Terraform Apply') {
            when {
                expression {
                    params.ACTION == 'CREATE'
                }
            }
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        terraform apply \
                            -input=false \
                            -auto-approve \
                            tfplan
                    '''
                }
            }
        }

        stage('Terraform Destroy') {
            when {
                expression {
                    params.ACTION == 'DESTROY'
                }
            }
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        terraform destroy \
                            -input=false \
                            -auto-approve
                    '''
                }
            }
        }

        stage('Terraform Output') {
            when {
                expression {
                    params.ACTION == 'CREATE'
                }
            }
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        echo "Terraform outputs:"
                        terraform output
                    '''
                }
            }
        }

        stage('Website Health Check') {
            when {
                expression {
                    params.ACTION == 'CREATE'
                }
            }
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        set -e

                        WEBSITE_URL=$(terraform output -raw cloudfront_url)

                        echo "CloudFront URL: ${WEBSITE_URL}"

                        echo "Waiting for CloudFront and website deployment..."

                        for i in $(seq 1 40); do
                            if curl -fsS \
                                --connect-timeout 10 \
                                "${WEBSITE_URL}/health.html" \
                                -o /dev/null; then

                                echo "Website health check successful."
                                exit 0
                            fi

                            echo "Attempt ${i}/40 failed. Waiting 30 seconds..."
                            sleep 30
                        done

                        echo "Website health check failed."
                        exit 1
                    '''
                }
            }
        }
    }

    post {
        success {
            echo "======================================"
            echo "PIPELINE SUCCESSFUL"
            echo "Selected action: ${params.ACTION}"
            echo "======================================"
        }

        failure {
            echo "======================================"
            echo "PIPELINE FAILED"
            echo "Selected action: ${params.ACTION}"
            echo "Check the Jenkins console output."
            echo "======================================"
        }

        aborted {
            echo "Pipeline was aborted by the user."
        }

        always {
            echo "Pipeline execution completed."
        }
    }
}
}

