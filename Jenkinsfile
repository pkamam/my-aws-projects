```groovy
pipeline {
    agent any

    options {
        timestamps()
        disableConcurrentBuilds()
        timeout(time: 60, unit: 'MINUTES')
    }

    parameters {
        choice(
            name: 'ACTION',
            choices: ['CREATE', 'DESTROY'],
            description: 'Choose CREATE or DESTROY infrastructure'
        )
    }

    environment {
        AWS_DEFAULT_REGION = 'us-east-1'
        TF_DIR = '.'
    }

    stages {

        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Terraform Version') {
            steps {
                sh '''
                    set -e
                    terraform version
                    aws --version
                '''
            }
        }

        stage('AWS Identity') {
            steps {
                sh '''
                    set -e
                    aws sts get-caller-identity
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

        stage('Terraform Format') {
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

        stage('Terraform Plan') {
            steps {
                script {
                    if (params.ACTION == 'CREATE') {
                        dir("${TF_DIR}") {
                            sh '''
                                set -e

                                echo "Creating Terraform plan..."

                                terraform plan \
                                    -input=false \
                                    -out=tfplan

                                terraform show -no-color tfplan > create-plan.txt

                                cat create-plan.txt
                            '''
                        }
                    } else if (params.ACTION == 'DESTROY') {
                        dir("${TF_DIR}") {
                            sh '''
                                set -e

                                echo "Creating Terraform destroy plan..."

                                terraform plan \
                                    -destroy \
                                    -input=false \
                                    -out=tfplan

                                terraform show -no-color tfplan > destroy-plan.txt

                                cat destroy-plan.txt
                            '''
                        }
                    } else {
                        error("Invalid ACTION selected: ${params.ACTION}")
                    }
                }
            }
        }

        stage('Approval') {
            steps {
                script {
                    def planFile = params.ACTION == 'CREATE' ?
                        'create-plan.txt' : 'destroy-plan.txt'

                    def planText = readFile("${TF_DIR}/${planFile}")

                    echo """
                    ==========================================
                    INFRASTRUCTURE ACTION: ${params.ACTION}
                    ==========================================

                    TERRAFORM PLAN:

                    ${planText}

                    ==========================================
                    """

                    def approval = input(
                        message: "Review the plan. Approve ${params.ACTION}?",
                        ok: "Approve ${params.ACTION}",
                        parameters: [
                            booleanParam(
                                name: 'CONFIRM',
                                defaultValue: false,
                                description: "Confirm ${params.ACTION} operation"
                            )
                        ]
                    )

                    if (approval != true) {
                        error("${params.ACTION} was not approved.")
                    }

                    echo "${params.ACTION} approved."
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
                        set -e

                        echo "Applying CREATE plan..."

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
                        set -e

                        echo "Executing DESTROY plan..."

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
                        set -e

                        echo "Terraform outputs:"

                        terraform output
                    '''
                }
            }
        }

        stage('Check ALB Response') {
            when {
                expression {
                    params.ACTION == 'CREATE'
                }
            }
            steps {
                dir("${TF_DIR}") {
                    script {
                        def albDns = sh(
                            script: 'terraform output -raw alb_dns_name',
                            returnStdout: true
                        ).trim()

                        if (!albDns) {
                            error("ALB DNS output is empty.")
                        }

                        echo "Checking ALB: http://${albDns}"

                        withEnv(["ALB_DNS=${albDns}"]) {
                            sh '''
                                set -e

                                success=0

                                for i in $(seq 1 20); do
                                    echo "ALB health check attempt $i"

                                    if curl -fsS \
                                        --connect-timeout 10 \
                                        --max-time 20 \
                                        "http://${ALB_DNS}/health.html"; then

                                        success=1
                                        break
                                    fi

                                    sleep 15
                                done

                                if [ "$success" -ne 1 ]; then
                                    echo "ALB health check failed."
                                    exit 1
                                fi

                                echo "ALB health check successful."
                            '''
                        }
                    }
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
                        def cloudfrontDomain = sh(
                            script: 'terraform output -raw cloudfront_domain_name',
                            returnStdout: true
                        ).trim()

                        if (!cloudfrontDomain) {
                            error("CloudFront domain output is empty.")
                        }

                        echo "Checking CloudFront: https://${cloudfrontDomain}"

                        withEnv(["CLOUDFRONT_DOMAIN=${cloudfrontDomain}"]) {
                            sh '''
                                set -e

                                success=0

                                for i in $(seq 1 20); do
                                    echo "CloudFront check attempt $i"

                                    if curl -fsS \
                                        --connect-timeout 10 \
                                        --max-time 30 \
                                        "https://${CLOUDFRONT_DOMAIN}/"; then

                                        success=1
                                        break
                                    fi

                                    sleep 20
                                done

                                if [ "$success" -ne 1 ]; then
                                    echo "CloudFront response check failed."
                                    exit 1
                                fi

                                echo "CloudFront response check successful."
                            '''
                        }
                    }
                }
            }
        }
    }

    post {
        success {
            echo """
            ==========================================
            PIPELINE COMPLETED SUCCESSFULLY
            ACTION: ${params.ACTION}
            BUILD: ${env.BUILD_NUMBER}
            ==========================================
            """
        }

        failure {
            echo """
            ==========================================
            PIPELINE FAILED
            ACTION: ${params.ACTION}
            BUILD: ${env.BUILD_NUMBER}
            Check console output.
            ==========================================
            """
        }

        aborted {
            echo "Pipeline aborted. ACTION: ${params.ACTION}"
        }

        always {
            echo "Pipeline execution finished. ACTION: ${params.ACTION}"
        }
    }
}
```
