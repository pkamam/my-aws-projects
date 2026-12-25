
pipeline {
    agent any

    parameters {
        choice(
            name: 'ACTION',
            choices: ['CREATE', 'DESTROY'],
            description: 'Choose whether to create or destroy Terraform-managed infrastructure.'
        )
    }

    environment {
        TF_DIR = '.'
        AWS_DEFAULT_REGION = 'us-east-1'
        TF_IN_AUTOMATION = 'true'
    }

    stages {

        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Terraform Version') {
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        terraform version
                    '''
                }
            }
        }

        stage('AWS Identity') {
            steps {
                sh '''
                    aws sts get-caller-identity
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

        stage('Terraform Format') {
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
            steps {
                dir("${TF_DIR}") {
                    script {
                        if (params.ACTION == 'CREATE') {
                            echo 'Preparing CREATE plan...'

                            sh '''
                                terraform plan \
                                    -input=false \
                                    -out=tfplan
                            '''

                        } else if (params.ACTION == 'DESTROY') {
                            echo 'Preparing DESTROY plan...'

                            sh '''
                                terraform plan \
                                    -destroy \
                                    -input=false \
                                    -out=tfplan
                            '''

                        } else {
                            error("Invalid ACTION selected: ${params.ACTION}")
                        }
                    }
                }
            }
        }

        stage('Approval') {
            steps {
                script {
                    echo "Selected action: ${params.ACTION}"

                    def approval = input(
                        message: "Do you approve Terraform ${params.ACTION}?",
                        ok: 'Continue',
                        parameters: [
                            booleanParam(
                                name: 'CONFIRM',
                                defaultValue: false,
                                description: "Confirm Terraform ${params.ACTION}"
                            )
                        ]
                    )

                    def approved = approval instanceof Map
                        ? approval['CONFIRM']
                        : approval

                    if (approved != true) {
                        error("Terraform ${params.ACTION} was not approved.")
                    }

                    echo "Terraform ${params.ACTION} approved."
                }
            }
        }

        stage('Terraform Apply - CREATE') {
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

        stage('Terraform Destroy - DESTROY') {
            when {
                expression {
                    params.ACTION == 'DESTROY'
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

        stage('Terraform Outputs') {
            when {
                expression {
                    params.ACTION == 'CREATE'
                }
            }
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        echo "========== TERRAFORM OUTPUTS =========="

                        terraform output

                        echo "========================================"
                    '''
                }
            }
        }

        stage('Check CloudFront Response') {
            when {
                expression {
                    params.ACTION == 'CREATE'
                }
            }
            steps {
                dir("${TF_DIR}") {
                    script {
                        def appUrl = sh(
                            script: 'terraform output -raw cloudfront_application_url',
                            returnStdout: true
                        ).trim()

                        if (!appUrl) {
                            error("CloudFront application URL is empty.")
                        }

                        echo "Checking application URL: ${appUrl}"

                        withEnv(["APP_URL=${appUrl}"]) {
                            sh '''
                                set -e

                                success=0

                                for i in $(seq 1 20); do
                                    echo "CloudFront check attempt $i of 20"

                                    if curl -fsS \
                                        --connect-timeout 10 \
                                        --max-time 30 \
                                        "$APP_URL" \
                                        -o /tmp/website-response.html; then

                                        success=1
                                        break
                                    fi

                                    echo "Application not responding yet. Waiting 20 seconds..."
                                    sleep 20
                                done

                                if [ "$success" -ne 1 ]; then
                                    echo "CloudFront application health check failed."
                                    exit 1
                                fi

                                echo "CloudFront application responded successfully."

                                echo "========== APPLICATION RESPONSE =========="
                                head -c 500 /tmp/website-response.html
                                echo
                                echo "==========================================="
                            '''
                        }
                    }
                }
            }
        }
    }

    post {
        success {
            echo "PIPELINE SUCCESSFUL - ACTION: ${params.ACTION}"
        }

        failure {
            echo "PIPELINE FAILED - ACTION: ${params.ACTION}"
            echo "Check the failed stage and Jenkins console output."
        }

        always {
            echo "Pipeline execution completed."
        }
    }
}
