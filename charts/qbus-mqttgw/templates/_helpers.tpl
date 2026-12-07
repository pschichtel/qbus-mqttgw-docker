{{/*
Expand the name of the chart.
*/}}
{{- define "qbus-mqttgw.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "qbus-mqttgw.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "qbus-mqttgw.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "qbus-mqttgw.labels" -}}
helm.sh/chart: {{ include "qbus-mqttgw.chart" . }}
{{ include "qbus-mqttgw.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "qbus-mqttgw.selectorLabels" -}}
app.kubernetes.io/name: {{ include "qbus-mqttgw.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Container image reference
*/}}
{{- define "qbus-mqttgw.image" -}}
{{- if .Values.image.digest }}
{{- printf "%s@%s" .Values.image.repository .Values.image.digest }}
{{- else }}
{{- printf "%s:%s" .Values.image.repository (.Values.image.tag | default .Chart.AppVersion) }}
{{- end }}
{{- end }}

{{/*
Name of the secret holding the MQTT credentials (empty if none is used)
*/}}
{{- define "qbus-mqttgw.secretName" -}}
{{- if .Values.mqtt.existingSecret }}
{{- .Values.mqtt.existingSecret }}
{{- else if or .Values.mqtt.username .Values.mqtt.password }}
{{- include "qbus-mqttgw.fullname" . }}
{{- end }}
{{- end }}

{{/*
Name of the PersistentVolumeClaim
*/}}
{{- define "qbus-mqttgw.claimName" -}}
{{- .Values.persistence.existingClaim | default (include "qbus-mqttgw.fullname" .) }}
{{- end }}

{{/*
TCP port of the MQTT broker: networkPolicy.mqtt.port, else the port in mqtt.broker,
else the scheme default (8883 for ssl://, 1883 otherwise)
*/}}
{{- define "qbus-mqttgw.mqttPort" -}}
{{- $broker := .Values.mqtt.broker | default "" }}
{{- if .Values.networkPolicy.mqtt.port }}
{{- .Values.networkPolicy.mqtt.port }}
{{- else if regexMatch ":[0-9]+/?$" $broker }}
{{- regexReplaceAll "^.*:([0-9]+)/?$" $broker "${1}" }}
{{- else if hasPrefix "ssl://" $broker }}
{{- 8883 }}
{{- else }}
{{- 1883 }}
{{- end }}
{{- end }}

{{/*
NetworkPolicy peers for the Qbus controllers: .Values.controllers as /32 plus networkPolicy.controllers.cidrs
*/}}
{{- define "qbus-mqttgw.controllerPeers" -}}
{{- range .Values.controllers }}
- ipBlock:
    cidr: {{ printf "%s/32" . | quote }}
{{- end }}
{{- range .Values.networkPolicy.controllers.cidrs }}
- ipBlock:
    cidr: {{ . | quote }}
{{- end }}
{{- end }}
