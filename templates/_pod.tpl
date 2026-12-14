{{- /* Pod template shared by the Deployment and the Rollout. */ -}}
{{- define "resume-service.podTemplate" -}}
metadata:
  labels:
    app.kubernetes.io/name: {{ include "resume-service.name" . }}
    {{- if and .Values.rollout .Values.rollout.enabled }}
    app.kubernetes.io/managed-by: argo-rollouts
    {{- end }}
  {{- if or .Values.config .Values.secret.create (and .Values.rollout .Values.rollout.enabled .Values.rollout.revision) }}
  annotations:
    {{- if .Values.config }}
    checksum/config: {{ include (print $.Template.BasePath "/configmap.yaml") . | sha256sum }}
    {{- end }}
    {{- if .Values.secret.create }}
    checksum/secret: {{ include (print $.Template.BasePath "/secret.yaml") . | sha256sum }}
    {{- end }}
    {{- if and .Values.rollout .Values.rollout.enabled .Values.rollout.revision }}
    resume-generator/rollout-revision: {{ .Values.rollout.revision | quote }}
    {{- end }}
  {{- end }}
spec:
  {{- if and .Values.serviceAccount (or .Values.serviceAccount.create .Values.serviceAccount.name) }}
  serviceAccountName: {{ include "resume-service.serviceAccountName" . }}
  {{- end }}
  {{- if and .Values.serviceAccount (hasKey .Values.serviceAccount "automountServiceAccountToken") }}
  automountServiceAccountToken: {{ .Values.serviceAccount.automountServiceAccountToken }}
  {{- end }}
  {{- with .Values.podSecurityContext }}
  securityContext:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  {{- with .Values.terminationGracePeriodSeconds }}
  terminationGracePeriodSeconds: {{ . }}
  {{- end }}
  {{- with .Values.imagePullSecrets }}
  imagePullSecrets:
    {{- toYaml . | nindent 4 }}
  {{- end }}
  containers:
    - name: {{ .Chart.Name }}
      image: "{{ .Values.image.repository }}:{{ .Values.image.tag }}"
      imagePullPolicy: {{ .Values.image.pullPolicy }}
      {{- with .Values.command }}
      command:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      {{- if .Values.service.enabled }}
      ports:
        - name: http
          containerPort: {{ .Values.service.targetPort }}
      {{- end }}
      {{- if or .Values.config .Values.existingSecret .Values.secret.create }}
      envFrom:
        {{- if .Values.config }}
        - configMapRef:
            name: {{ include "resume-service.name" . }}
        {{- end }}
        {{- if .Values.secret.create }}
        - secretRef:
            name: {{ include "resume-service.name" . }}
        {{- end }}
        {{- if .Values.existingSecret }}
        - secretRef:
            name: {{ .Values.existingSecret | quote }}
        {{- end }}
      {{- end }}
      {{- with .Values.livenessProbe }}
      livenessProbe:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      {{- with .Values.readinessProbe }}
      readinessProbe:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      {{- with .Values.startupProbe }}
      startupProbe:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      {{- with .Values.securityContext }}
      securityContext:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      {{- with .Values.volumeMounts }}
      volumeMounts:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      resources:
        {{- toYaml .Values.resources | nindent 8 }}
  {{- with .Values.volumes }}
  volumes:
    {{- toYaml . | nindent 4 }}
  {{- end }}
{{- end -}}
