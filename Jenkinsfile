
pipeline {
    agent any

    parameters {
        choice(
            name: 'ACTION',
            choices: ['CREATE', 'DESTROY'],
            description: 'Choose CREATE or DESTROY'
        )
    }

    environment {
        AWS_DEFAULT_REGION = 'us-east-1'
        TF_IN_AUTOMATION = 'true'
        TF_STATE_BUCKET = 'pkamam-terraform-state-2026'
        TF_STATE_KEY = 'static-website/terraform.tfstate'
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('AWS Identity') {
            steps {
                sh 'aws sts get-caller-identity'
            }
        }

        stage('Terraform Init') {
            steps {
                sh 'terraform init -input=false'
            }
        }

        stage('Terraform Validate') {
            when {
                expression { params.ACTION == 'CREATE' }
            }
            steps {
                sh '''
                    terraform fmt -check -recursive
                    terraform validate
                '''
            }
        }

        stage('Terraform Plan') {
            steps {
                script {
                    if (params.ACTION == 'CREATE') {
                        sh 'terraform plan -input=false -out=tfplan'
                    } else {
                        sh 'terraform plan -destroy -input=false -out=tfplan'
                    }
                }
            }
        }

        stage('Approval') {
            steps {
                script {
                    def answer = input(
                        message: "Approve ${params.ACTION}?",
                        ok: 'Proceed',
                        parameters: [
                            booleanParam(
                                name: 'CONFIRM',
                                defaultValue: false,
                                description: 'I understand this action'
                            )
                        ]
                    )

                    def approved = answer instanceof Map ?
                        answer['CONFIRM'] : answer

                    if (approved != true) {
                        error('Operation not approved')
                    }
                }
            }
        }

        stage('Terraform Apply') {
            steps {
                sh 'terraform apply -input=false -auto-approve tfplan'
            }
        }

        stage('Verify Empty Terraform State') {
            when {
                expression { params.ACTION == 'DESTROY' }
            }
            steps {
                sh '''
                    echo "Checking Terraform state..."

                    terraform state list > state-list.txt

                    if [ -s state-list.txt ]; then
                        echo "ERROR: Terraform still tracks resources:"
                        cat state-list.txt
                        exit 1
                    fi

                    echo "Terraform state contains no managed resources."
                '''
            }
        }

        stage('Remove Terraform Backend') {
            when {
                expression { params.ACTION == 'DESTROY' }
            }
            steps {
                input(
                    message: 'Final confirmation: permanently delete the Terraform state object and backend S3 bucket?',
                    ok: 'Delete backend'
                )

                sh '''
                    set -e

                    echo "Checking backend contents..."

                    aws s3api list-objects-v2 \
                      --bucket "$TF_STATE_BUCKET" \
                      --output json > backend-objects.json

                    COUNT=$(jq '.Contents // [] | length' backend-objects.json)

                    if [ "$COUNT" -gt 1 ]; then
                        echo "ERROR: Backend contains additional objects."
                        jq -r '.Contents[].Key' backend-objects.json
                        exit 1
                    fi

                    KEY=$(jq -r '.Contents[0].Key // empty' backend-objects.json)

                    if [ "$KEY" != "$TF_STATE_KEY" ]; then
                        echo "ERROR: Unexpected backend object: $KEY"
                        exit 1
                    fi

                    echo "Removing Terraform state object..."
                    aws s3api delete-object \
                      --bucket "$TF_STATE_BUCKET" \
                      --key "$TF_STATE_KEY"

                    echo "Deleting Terraform backend bucket..."
                    aws s3api delete-bucket \
                      --bucket "$TF_STATE_BUCKET" \
                      --region "$AWS_DEFAULT_REGION"

                    echo "Terraform backend deleted."
                '''
            }
        }
    }

    post {
        success {
            echo "PIPELINE SUCCESSFUL: ${params.ACTION}"
        }

        failure {
            echo "PIPELINE FAILED: ${params.ACTION}"
        }

        always {
            echo 'Pipeline execution completed.'
        }
    }
}

