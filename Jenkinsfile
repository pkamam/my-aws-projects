pipeline {
    agent any

    options {
        timestamps()
        timeout(time: 60, unit: 'MINUTES')
        skipDefaultCheckout(true)
        disableConcurrentBuilds()
    }

    parameters {
        choice(
            name: 'ACTION',
            choices: ['CREATE', 'DESTROY'],
            description: 'CREATE CloudFront infrastructure or DESTROY CloudFront infrastructure while retaining the S3 bucket and application files.'
        )
    }

    environment {
        AWS_DEFAULT_REGION = 'us-east-1'
        TF_DIR = '.'
        TF_PLAN = 'tfplan'
        S3_BUCKET = 'pkamam-static-website-bucket-2026'
        S3_OBJECT_KEY = 'frozenyogurtshop/index.html'
    }

    stages {

        stage('Git Checkout') {
            steps {
                echo 'Checking out source code from GitHub...'
                checkout scm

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
                        set -e
                        terraform init -input=false
                    '''
                }
            }
        }

        stage('Terraform Format Check') {
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        set -e
                        terraform fmt -check -recursive
                    '''
                }
            }
        }

        stage('Terraform Validate') {
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        set -e
                        terraform validate
                    '''
                }
            }
        }

        stage('Verify Existing S3 Application') {
            when {
                expression { params.ACTION == 'CREATE' }
            }
            steps {
                sh '''
                    set -e

                    echo "Checking that the existing application is present in S3..."

                    aws s3api head-object \
                        --bucket "${S3_BUCKET}" \
                        --key "${S3_OBJECT_KEY}" \
                        --region "${AWS_DEFAULT_REGION}"

                    echo "Existing S3 application object verified."
                '''
            }
        }

        stage('Terraform CREATE Plan') {
            when {
                expression { params.ACTION == 'CREATE' }
            }
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        set -e

                        echo "Creating Terraform CREATE plan..."

                        terraform plan \
                            -input=false \
                            -out="${TF_PLAN}"

                        terraform show -no-color "${TF_PLAN}" > create-plan.txt

                        echo "Checking that the existing S3 bucket is not being destroyed..."

                        if grep -q 'aws_s3_bucket.website_bucket.*will be destroyed' create-plan.txt; then
                            echo "ERROR: Terraform is planning to destroy the existing S3 bucket."
                            exit 1
                        fi

                        echo "S3 bucket destruction check passed."
                    '''
                }
            }
        }

        stage('Terraform DESTROY Plan') {
            when {
                expression { params.ACTION == 'DESTROY' }
            }
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        set -e

                        echo "Creating targeted DESTROY plan."
                        echo "The S3 bucket and public access block will be retained."

                        terraform plan \
                            -input=false \
                            -destroy \
                            -target=aws_cloudfront_distribution.website_cdn \
                            -target=aws_cloudfront_function.website_rewrite \
                            -target=aws_cloudfront_origin_access_control.s3_oac \
                            -target=aws_s3_bucket_policy.allow_cloudfront \
                            -out="${TF_PLAN}"

                        terraform show -no-color "${TF_PLAN}" > destroy-plan.txt

                        echo "Checking that the S3 bucket is not being destroyed..."

                        if grep -q 'aws_s3_bucket.website_bucket.*will be destroyed' destroy-plan.txt; then
                            echo "ERROR: DESTROY plan includes the S3 bucket."
                            exit 1
                        fi

                        if grep -q 'aws_s3_bucket_public_access_block.block_public.*will be destroyed' destroy-plan.txt; then
                            echo "ERROR: DESTROY plan includes the public access block."
                            exit 1
                        fi

                        echo "S3 retention checks passed."
                    '''
                }
            }
        }

        stage('Manual Approval') {
            steps {
                script {
                    if (params.ACTION == 'CREATE') {
                        input(
                            message: 'You selected CREATE. Review the Terraform CREATE plan. Proceed?',
                            ok: 'Approve CREATE'
                        )
                    } else {
                        input(
                            message: 'You selected DESTROY. This removes CloudFront infrastructure but retains the S3 bucket, application files and public access block. Review the DESTROY plan. Proceed?',
                            ok: 'Approve DESTROY'
                        )
                    }
                }
            }
        }

        stage('Terraform Apply - CREATE') {
            when {
                expression { params.ACTION == 'CREATE' }
            }
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        set -e

                        echo "Applying CREATE plan..."

                        terraform apply \
                            -input=false \
                            -auto-approve \
                            "${TF_PLAN}"

                        echo "CREATE completed successfully."
                    '''
                }
            }
        }

        stage('Terraform Apply - DESTROY') {
            when {
                expression { params.ACTION == 'DESTROY' }
            }
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        set -e

                        echo "Applying targeted DESTROY plan..."

                        terraform apply \
                            -input=false \
                            -auto-approve \
                            "${TF_PLAN}"

                        echo "CloudFront infrastructure destroyed."
                        echo "S3 bucket and application files retained."
                    '''
                }
            }
        }

        stage('Terraform Output') {
            when {
                expression { params.ACTION == 'CREATE' }
            }
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        set -e

                        echo "Terraform outputs:"
                        terraform output
                    '''
                }
            }
        }

        stage('Website Health Check') {
            when {
                expression { params.ACTION == 'CREATE' }
            }
            steps {
                dir("${TF_DIR}") {
                    sh '''
                        set -e

                        WEBSITE_URL=$(terraform output -raw cloudfront_application_url)

                        echo "Testing application:"
                        echo "${WEBSITE_URL}"

                        echo "Waiting for CloudFront application response..."

                        for i in $(seq 1 40); do

                            if curl -fsSL \
                                --connect-timeout 10 \
                                --max-time 30 \
                                "${WEBSITE_URL}" \
                                -o /dev/null; then

                                echo "SUCCESS: Application is accessible through CloudFront."
                                exit 0
                            fi

                            echo "Attempt ${i}/40 failed. Waiting 30 seconds..."
                            sleep 30
                        done

                        echo "ERROR: CloudFront application health check failed."
                        exit 1
                    '''
                }
            }
        }

        stage('Verify S3 Retention') {
            when {
                expression { params.ACTION == 'DESTROY' }
            }
            steps {
                sh '''
                    set -e

                    echo "Verifying that the S3 bucket still exists..."

                    aws s3api head-bucket \
                        --bucket "${S3_BUCKET}"

                    echo "Verifying that the application object still exists..."

                    aws s3api head-object \
                        --bucket "${S3_BUCKET}" \
                        --key "${S3_OBJECT_KEY}" \
                        --region "${AWS_DEFAULT_REGION}"

                    echo "SUCCESS: S3 bucket and application file are retained."
                '''
            }
        }
    }

    post {
        success {
            script {
                if (params.ACTION == 'CREATE') {
                    echo '''
                    ==========================================
                    CREATE PIPELINE SUCCESSFUL
                    ==========================================
                    CloudFront infrastructure created.
                    Existing S3 bucket retained.
                    Application health check completed.
                    ==========================================
                    '''
                } else {
                    echo '''
                    ==========================================
                    DESTROY PIPELINE SUCCESSFUL
                    ==========================================
                    CloudFront infrastructure removed.
                    S3 bucket retained.
                    Application files retained.
                    Public access block retained.
                    ==========================================
                    '''
                }
            }
        }

        failure {
            echo '''
            ==========================================
            PIPELINE FAILED
            ==========================================
            Check the Jenkins console output.
            Check the Terraform plan and AWS resources.
            No automatic rollback is performed.
            ==========================================
            '''
        }

        aborted {
            echo 'Pipeline was aborted. Check the Terraform state and AWS resources before retrying.'
        }

        always {
            echo "Pipeline finished. ACTION=${params.ACTION}"
        }
    }
}
