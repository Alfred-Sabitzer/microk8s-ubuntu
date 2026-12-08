#!/bin/sh
############################################################################################
# Build Go Module
############################################################################################
rm -f ./webhook
go mod init webhook
go mod tidy
go mod download
go mod verify
CGO_ENABLED=0
GOOS=linux
go build -a -ldflags '-extldflags "-static"' -o ./webhook webhook.go