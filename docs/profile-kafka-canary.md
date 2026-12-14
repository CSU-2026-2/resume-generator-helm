# Profile-service, Kafka и Canary (`team1-ns`)

## 1. Состав

| Application | Values | Создаёт |
|---|---|---|
| `team1-kafka` | `kafka/values.yaml` | StatefulSet брокера, два Service, Job топиков |
| `team1-profile` | `values.yaml`, `values-profile.yaml` | `Rollout` API, Service, ConfigMap, `ExternalSecret`, `AnalysisTemplate` |
| `team1-profile-worker` | `values.yaml`, `values-profile.yaml`, `values-profile-worker.yaml` | `Deployment` воркера |

Манифесты — в `argocd/`. Порядок первого запуска: секрет в OpenBao, `team1-kafka`, `team1-profile`, `team1-profile-worker`.

## 2. Kafka

- Один брокер KRaft, `apache/kafka:4.3.2`, чарт `kafka/`. Адрес: `team1-kafka.team1-ns.svc.cluster.local:9092`.
- Топики `resume.generate` и `resume.generated`, по 3 партиции. Их создаёт Job `team1-kafka-create-topics`, хук Argo CD `PostSync`. Автосоздание топиков выключено.
- PVC `data-team1-kafka-0`, `local-path`, 2 Gi.

## 3. Секреты

OpenBao `secret/profile-service`, поле `db_password`. `ExternalSecret team1-profile-service` переносит его в Secret `team1-profile-secret`, ключ `DB_PASSWORD`. Воркер читает тот же Secret.

## 4. Ресурсы

Квота `team-compute`: 2 CPU и 4 GiB, по requests и по limits.

| Компонент | Подов | Requests | Limits |
|---|---|---|---|
| `team1-auth-service` | 1 | `50m / 64Mi` | `200m / 192Mi` |
| `team1-web-ui` | 1 | `25m / 32Mi` | `100m / 96Mi` |
| `team1-kafka` | 1 | `100m / 384Mi` | `500m / 768Mi` |
| `team1-profile-service` | 2 | `64m / 64Mi` | `200m / 192Mi` |
| `team1-profile-worker` | 1 | `50m / 64Mi` | `100m / 192Mi` |
| `team1-generator-service` | 1–3 (HPA) | `80m / 128Mi` | `100m / 256Mi` |

Итог по limits с тремя подами генератора: `1600m / 2400Mi`. На шаге canary появляются четвёртый под API (`200m`) и Job анализа (`100m`), итого `1900m`.

## 5. Canary API

- `Rollout` на 2 пода. Шаги: `setWeight: 50`, анализ, `setWeight: 100`.
- Трафик делит общий Service: доля canary равна доле подов. Gateway API plugin команде недоступен.
- Анализ: Job из образа сервиса 12 раз через 5 секунд запрашивает `/ready` и `/api/v1/profile` без токена и с токеном. Ожидается `200` и `401`. Расхождение — анализ провален.
- Раскатку запускает изменение пода: новый тег образа или `rollout.revision`.

Релиз: PR в `main` репозитория `resume-generator` → CI → PR с тегом в `values-profile.yaml` → мерж → Argo CD → Rollout.

Отказ: при провале анализа canary удаляется, stable остаётся, статус `Degraded` (`RolloutAborted`). Git не откатывается, рабочую версию возвращает Revert PR.

Ограничения:
- один шаг, 50%;
- `ConfigMap` общий для stable и canary, изменение конфигурации canary не изолирует;
- проверка дымовая, 36 запросов за минуту.

## 6. Команды

```bash
kubectl get rollout,deployment,statefulset -n team1-ns
kubectl get rollout team1-profile-service -n team1-ns -w
kubectl get analysisruns,pods -n team1-ns -w
kubectl logs job/<AnalysisRun>.smoke.1 -n team1-ns

kubectl port-forward svc/team1-profile-service 18080:8080 -n team1-ns
curl -s localhost:18080/metrics | grep -E '^profile_(circuit_breaker|auth_verifications)'
```

## 7. Circuit Breaker

Метрики API: `profile_circuit_breaker_state{breaker,state}`, `profile_circuit_breaker_opens_total{breaker}`, `profile_auth_verifications_total{outcome}`, `profile_http_requests_total{path,status}`.

Эксперимент `network delay profile → auth` для Chaos Mesh, не прогонялся:

```yaml
apiVersion: chaos-mesh.org/v1alpha1
kind: NetworkChaos
metadata:
  name: profile-auth-delay
  namespace: team1-ns
spec:
  action: delay
  mode: all
  selector:
    labelSelectors:
      app.kubernetes.io/name: team1-profile-service
  direction: to
  target:
    mode: all
    selector:
      labelSelectors:
        app.kubernetes.io/name: team1-auth-service
  delay:
    latency: "2s"
    correlation: "100"
    jitter: "0ms"
  duration: "2m"
```

Задержка 2 s больше таймаута 1 s: после 5 запросов подряд Breaker открывается (`state="open"` равно 1, все защищённые запросы получают `503`). После снятия задержки первый пробный запрос его закрывает.
