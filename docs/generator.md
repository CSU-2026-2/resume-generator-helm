# generator-service

Внутренний сервис генерации резюме: консьюмер `resume.generate`, рендер, продюсер `resume.generated`. Код и тесты — в `resume-generator/services/generator-service`.

## 1. Состав

- Приложение Argo CD `team1-generator` ([argocd/team1-generator.yaml](../argocd/team1-generator.yaml)): `values.yaml` + `values-generator.yaml`.
- Deployment, Service, ServiceAccount и HPA `team1-generator-service`, ConfigMap с настройками.
- Ресурсы: requests `80m / 128Mi`, limits `100m / 256Mi`; `terminationGracePeriodSeconds: 30` (больше срока публикации 10 с и ожидания консьюмера 20 с).

## 2. HPA

`autoscaling/v2` по CPU: от 1 до 3 реплик, цель 60 % от request. Верхняя граница равна числу партиций `resume.generate`. `scaleDown` ждёт 60 с устойчиво низкой загрузки. В Deployment поле `replicas` не задаётся, иначе Argo CD возвращало бы его к значению из Git.

## 3. Проверка

Нагрузка — из корня `resume-generator`, три терминала:

```bash
python loadtest/load.py --rate 5 --duration 120
kubectl get hpa -n team1-ns -w
watch kubectl top pods -n team1-ns
```

Graceful shutdown под нагрузкой — заявки не теряются, каждое резюме становится `ready`:

```bash
kubectl delete pod -n team1-ns -l app.kubernetes.io/name=team1-generator-service
```

Метрики (http://127.0.0.1:18084/metrics):

```bash
kubectl port-forward svc/team1-generator-service 18084:8080 -n team1-ns
curl -s localhost:18084/metrics | grep -E '^generator_'
```

Релиз: PR в `main` репозитория `resume-generator` → CI → PR с тегом в `values-generator.yaml` → мерж → Argo CD.
