package main

import rego.v1

is_deploy if input.kind == "Deployment"

containers := input.spec.template.spec.containers

container_nonroot(c) if c.securityContext.runAsNonRoot == true

pod_nonroot if input.spec.template.spec.securityContext.runAsNonRoot == true

deny contains msg if {
	is_deploy
	some c in containers
	not c.resources.limits.cpu
	msg := sprintf("RULE no-limits: container '%s' has no cpu limit", [c.name])
}

deny contains msg if {
	is_deploy
	some c in containers
	not c.resources.limits.memory
	msg := sprintf("RULE no-limits: container '%s' has no memory limit", [c.name])
}

deny contains msg if {
	is_deploy
	some c in containers
	not pod_nonroot
	not container_nonroot(c)
	msg := sprintf("RULE no-root: container '%s' must set runAsNonRoot: true", [c.name])
}

deny contains msg if {
	is_deploy
	some c in containers
	endswith(c.image, ":latest")
	msg := sprintf("RULE no-latest-tag: container '%s' uses image '%s'", [c.name, c.image])
}

deny contains msg if {
	is_deploy
	some c in containers
	not contains(c.image, ":")
	msg := sprintf("RULE no-latest-tag: container '%s' image '%s' has no tag", [c.name, c.image])
}

deny contains msg if {
	is_deploy
	some c in containers
	not c.readinessProbe
	msg := sprintf("RULE probes: container '%s' has no readinessProbe", [c.name])
}

deny contains msg if {
	is_deploy
	some c in containers
	not c.livenessProbe
	msg := sprintf("RULE probes: container '%s' has no livenessProbe", [c.name])
}

deny contains msg if {
	input.kind == "Secret"
	count(object.get(input, "data", {})) > 0
	msg := sprintf("RULE no-plain-secret: Secret '%s' has data in Git", [input.metadata.name])
}

deny contains msg if {
	input.kind == "Secret"
	count(object.get(input, "stringData", {})) > 0
	msg := sprintf("RULE no-plain-secret: Secret '%s' has stringData in Git", [input.metadata.name])
}
