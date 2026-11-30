pipeline {
    agent {
        kubernetes {
            cloud 'kubernetes'
            namespace 'jenkins'
            serviceAccount 'jenkins-infra'
            defaultContainer 'terraform'
            yaml '''
apiVersion: v1
kind: Pod
spec:
  serviceAccountName: jenkins-infra
  automountServiceAccountToken: false
  volumes:
    - name: yandex-oidc-token
      projected:
        sources:
          - serviceAccountToken:
              path: token
              audience: ycaud
              expirationSeconds: 3600
    - name: terraform-inputs
      secret:
        secretName: jenkins-terraform-inputs
  containers:
    - name: terraform
      image: alpine:3.22
      command:
        - /bin/sh
        - -c
        - cat
      tty: true
      envFrom:
        - configMapRef:
            name: jenkins-wif-config
      volumeMounts:
        - name: yandex-oidc-token
          mountPath: /var/run/secrets/tokens
          readOnly: true
        - name: terraform-inputs
          mountPath: /var/run/terraform-inputs
          readOnly: true
'''
        }
    }

    options {
        timestamps()
        disableConcurrentBuilds()
        timeout(time: 60, unit: 'MINUTES')
    }

    environment {
        TF_IN_AUTOMATION = 'true'
        TF_INPUT = 'false'
    }

    stages {
        stage('Получение исходного кода') {
            steps {
                checkout scm
            }
        }

        stage('Подготовка инструментов Terraform') {
            steps {
                sh '''
                    set -eu
                    apk add --no-cache aws-cli bash ca-certificates coreutils curl jq unzip

                    case "$(uname -m)" in
                      x86_64) TF_ARCH=amd64 ;;
                      aarch64) TF_ARCH=arm64 ;;
                      *) echo "Неподдерживаемая архитектура: $(uname -m)" >&2; exit 1 ;;
                    esac

                    TF_VERSION=1.12.0
                    cd /tmp

                    curl -fsSLo terraform.zip \
                      "https://releases.hashicorp.com/terraform/${TF_VERSION}/terraform_${TF_VERSION}_linux_${TF_ARCH}.zip"

                    curl -fsSLo SHA256SUMS \
                      "https://releases.hashicorp.com/terraform/${TF_VERSION}/terraform_${TF_VERSION}_SHA256SUMS"

                    grep "terraform_${TF_VERSION}_linux_${TF_ARCH}.zip$" SHA256SUMS \
                      | sha256sum -c -

                    unzip -oq terraform.zip -d /usr/local/bin
                    chmod 0755 /usr/local/bin/terraform

                    terraform version
                    aws --version
                    jq --version
                '''
            }
        }

        stage('Аутентификация WIF и план Terraform') {
            steps {
                sh 'bash ci/wif-terraform.sh plan'
            }
        }

        stage('Подтверждение изменений инфраструктуры') {
            steps {
                timeout(time: 30, unit: 'MINUTES') {
                    input(
                        message: 'План Terraform проверен. Разрешить применение изменений в Yandex Cloud?',
                        ok: 'Применить изменения инфраструктуры'
                    )
                }
            }
        }

        stage('Применение изменений Terraform') {
            steps {
                sh 'bash ci/wif-terraform.sh apply'
            }
        }
    }

    post {
        always {
            deleteDir()
        }
    }
}
