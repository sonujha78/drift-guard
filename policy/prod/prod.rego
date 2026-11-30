package main

import rego.v1

deny contains msg if {
	input.kind == "Deployment"
	input.spec.replicas < 2
	msg := sprintf("RULE prod-replicas: prod Deployment '%s' has %d replica(s), need at least 2", [input.metadata.name, input.spec.replicas])
}
