{{- define "team1-kafka.fullname" -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "team1-kafka.selectorLabels" -}}
app.kubernetes.io/name: {{ include "team1-kafka.fullname" . }}
app.kubernetes.io/component: broker
{{- end -}}
