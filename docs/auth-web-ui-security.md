# Auth, Web UI и безопасность (`team1-ns`)

Документ описывает развёртывание и настройки безопасности для `auth-service` и `web-ui` через общий Helm-чарт `resume-service`.

## 1. Секреты в OpenBao + ExternalSecret

В кластере развёрнуты OpenBao и External Secrets Operator (`SecretStore/openbao`, API `external-secrets.io/v1`). Пароли и ключи подписи JWT **не хранятся в Git**:

1. Войдите в https://openbao.kubepractice.ru (`Namespace: team1-ns`, метод **Username / userpass**, логин `team1`).
2. Откройте **Secrets → secret → Create secret** и укажите путь **`auth-service`**.
3. Добавьте два поля:
   - `db_password` — пароль от выданной PostgreSQL БД `team1`.
   - `jwt_secret` — случайная строка длиной от 32 символов (например, сгенерированная через `openssl rand -hex 32`).
4. `ExternalSecret` из [values-auth.yaml](../values-auth.yaml) синхронизирует их в Kubernetes Secret `team1-auth-secret` (ключи `DB_PASSWORD` и `JWT_SECRET`) с периодом `1m`.

## 2. Меры безопасности и изоляции

- **Least-privilege ServiceAccount:** у `team1-auth-service` и `team1-web-ui` создаются отдельные `ServiceAccount` с `automountServiceAccountToken: false`.
- **Hardening контейнеров (`securityContext`):**
  - `runAsNonRoot: true` (`65532:65532` для `auth-service`, `101:101` для `web-ui`);
  - `allowPrivilegeEscalation: false`;
  - `readOnlyRootFilesystem: true` (для `nginx-unprivileged` смонтирован `emptyDir` на `/tmp`, лимит `16Mi`);
  - `capabilities.drop: ["ALL"]`, `seccompProfile.type: RuntimeDefault`.
- **Бюджет квоты namespace `team1-ns` (2 CPU / 4 GiB RAM):**
  - `team1-auth-service`: requests `50m / 64Mi`, limits `200m / 192Mi`;
  - `team1-web-ui`: requests `25m / 32Mi`, limits `100m / 96Mi`.
- **Кластерный RBAC и NetworkPolicy:** сервисный аккаунт команды `team1` в общем кластере имеет права только на ресурсы приложения в `team1-ns` (создание `Role`, `RoleBinding` и `NetworkPolicy` запрещено администратором кластера, чтобы команды не затронули друг друга). Поэтому они не включаются в Helm-релиз (иначе Argo CD вернёт `Forbidden`), а разграничение доступа реализовано через JWT/AuthZ и изоляцию на уровне `ServiceAccount` + схемы БД `auth`.

## 3. Подключение в Argo CD

1. Убедитесь, что PR из `resume-generator` (`feat/auth-service` и `feat/web-ui`) вмержены в `main` и образы появились в GHCR, а `values-auth.yaml` / `values-web-ui.yaml` содержат актуальные `sha-*` теги (или обновились через CI).
2. Создайте в https://argocd.kubepractice.ru два приложения по манифестам:
   - [argocd/team1-auth.yaml](../argocd/team1-auth.yaml) (`team1-auth`, `Project: team1`, `Namespace: team1-ns`, values: `values.yaml` + `values-auth.yaml`)
   - [argocd/team1-web-ui.yaml](../argocd/team1-web-ui.yaml) (`team1-web-ui`, `Project: team1`, `Namespace: team1-ns`, values: `values.yaml` + `values-web-ui.yaml`)
   - `CreateNamespace` не включать (namespace `team1-ns` уже создан).

## 4. Публикация по HTTPS (`*.kubepractice.ru`)

В [values-web-ui.yaml](../values-web-ui.yaml) подготовлены оба варианта (по умолчанию выключены, чтобы не ломать деплой до подтверждения параметров кластерного шлюза):
- **`httproute`** (`gateway.networking.k8s.io/v1`, для кластеров с `gateway-access: enabled`)
- **`ingress`** (`networking.k8s.io/v1`)

После подтверждения имени `Gateway` / `IngressClass` и домена команды достаточно поставить `enabled: true` для нужного варианта в `values-web-ui.yaml`.
