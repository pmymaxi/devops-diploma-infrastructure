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
        disableConcurrentBuilds()
        timeout(time: 60, unit: 'MINUTES')
    }

    environment {
        TF_IN_AUTOMATION = 'true'
        TF_INPUT = 'false'
        TF_CLI_CONFIG_FILE = '/tmp/terraform.rc'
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
                    apk add --no-cache aws-cli bash ca-certificates coreutils curl jq unzip su-exec

                    cat > /tmp/terraform.rc <<'TFRC'
provider_installation {
  network_mirror {
    url = "https://terraform-mirror.yandexcloud.net/"
    include = ["registry.terraform.io/*/*"]
  }
  direct {
    exclude = ["registry.terraform.io/*/*"]
  }
}
TFRC
                    chmod 0644 /tmp/terraform.rc

                    case "$(uname -m)" in
                      x86_64) TF_ARCH=amd64 ;;
                      aarch64) TF_ARCH=arm64 ;;
                      *) echo "Неподдерживаемая архитектура: $(uname -m)" >&2; exit 1 ;;
                    esac

                    TF_VERSION=1.12.0
                    cd /tmp

                    TF_ARCHIVE="terraform_${TF_VERSION}_linux_${TF_ARCH}.zip"
                    TF_MIRROR="https://hashicorp-releases.yandexcloud.net/terraform/${TF_VERSION}"
                    TF_OFFICIAL="https://releases.hashicorp.com/terraform/${TF_VERSION}"

                    download_terraform_file() {
                      FILE_NAME="$1"

                      echo "Загрузка ${FILE_NAME}..."

                      if curl -fL --retry 2 --connect-timeout 15 --max-time 180 \
                        -o "$FILE_NAME" "${TF_MIRROR}/${FILE_NAME}"; then
                        echo "Источник: зеркало Yandex Cloud."
                        return 0
                      fi

                      echo "Зеркало недоступно. Пробуем HashiCorp..." >&2

                      if curl -fL --retry 2 --connect-timeout 15 --max-time 180 \
                        -o "$FILE_NAME" "${TF_OFFICIAL}/${FILE_NAME}"; then
                        echo "Источник: HashiCorp."
                        return 0
                      fi

                      echo "Не удалось загрузить ${FILE_NAME} ни из одного источника." >&2
                      return 1
                    }

                    download_terraform_file "$TF_ARCHIVE"
                    download_terraform_file "terraform_${TF_VERSION}_SHA256SUMS"

                    echo "Проверка контрольной суммы Terraform..."
                    grep "  ${TF_ARCHIVE}$" "terraform_${TF_VERSION}_SHA256SUMS" | sha256sum -c -

                    unzip -oq "$TF_ARCHIVE" -d /usr/local/bin
                    chmod 0755 /usr/local/bin/terraform

                    terraform version
                    aws --version
                    jq --version
                '''
            }
        }

        stage('Аутентификация WIF и план Terraform') {
            steps {
                sh 'su-exec 1000:1000 bash ci/wif-terraform.sh plan'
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
                sh 'su-exec 1000:1000 bash ci/wif-terraform.sh apply'
            }
        }
    }

    post {
        always {
            deleteDir()
        }
    }
}
