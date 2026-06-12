{{/*
Argo CD platform chart helpers
*/}}

{{- define "argocd-platform.namespace" -}}
{{ .Values.global.namespaceOverride | default "argocd" }}
{{- end -}}
