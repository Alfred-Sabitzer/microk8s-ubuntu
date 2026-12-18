#!/bin/bash
############################################################################################
#
# Test Webhook
#
############################################################################################
#shopt -o -s errexit    #—Terminates  the shell script  if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it is executed.
#shopt -o -s nounset #-No Variables without definition
set -euo pipefail

base_url=${1:-http://127.0.0.1:8080}
base_url=${base_url%/}
status=0

payload='{
  "status": "firing",
  "commonLabels": {
    "alertname": "WebhookTest",
    "severity": "critical"
  },
  "alerts": [
    {
      "status": "firing",
      "labels": {
        "alertname": "WebhookTest",
        "instance": "localhost"
      },
      "annotations": {
        "summary": "Test alert from test-webhooks.sh",
        "description": "Test delivery to the configured webhook integrations."
      },
      "startsAt": "2026-12-07T15:00:00Z"
    }
  ]
}'

duplicatipayload='{
  "Data": {
    "DeletedFiles": 0,
    "DeletedFolders": 0,
    "ModifiedFiles": 0,
    "ExaminedFiles": 27,
    "OpenedFiles": 0,
    "AddedFiles": 0,
    "SizeOfModifiedFiles": 0,
    "SizeOfAddedFiles": 0,
    "SizeOfExaminedFiles": 31851585,
    "SizeOfOpenedFiles": 0,
    "NotProcessedFiles": 0,
    "AddedFolders": 0,
    "TooLargeFiles": 0,
    "FilesWithError": 0,
    "TimestampChangedFiles": 0,
    "ModifiedFolders": 0,
    "ModifiedSymlinks": 0,
    "AddedSymlinks": 0,
    "DeletedSymlinks": 0,
    "PartialBackup": false,
    "Dryrun": false,
    "MainOperation": "Backup",
    "CompactResults": null,
    "VacuumResults": null,
    "DeleteResults": {
      "DeletedSetsActualLength": 0,
      "DeletedSets": [],
      "Dryrun": false,
      "MainOperation": "Delete",
      "CompactResults": null,
      "ParsedResult": "Success",
      "Interrupted": false,
      "Version": "2.4.1.2 (2.4.1.2_stable_2026-11-30)",
      "EndTime": "2026-12-08T19:43:48.6715768Z",
      "BeginTime": "2026-12-08T19:43:48.6709821Z",
      "Duration": "00:00:00.0005947",
      "MessagesActualLength": 0,
      "WarningsActualLength": 0,
      "ErrorsActualLength": 0,
      "BackendStatistics": {
        "RemoteCalls": 5,
        "BytesUploaded": 0,
        "BytesDownloaded": 32283063,
        "FilesUploaded": 0,
        "FilesDownloaded": 3,
        "FilesDeleted": 0,
        "FoldersCreated": 0,
        "RetryAttempts": 0,
        "UnknownFileSize": 0,
        "UnknownFileCount": 0,
        "KnownFileCount": 6,
        "KnownFileSize": 53528366,
        "KnownFilesets": 2,
        "LastBackupDate": "2026-12-08T17:20:32+01:00",
        "BackupListCount": 2,
        "TotalQuotaSpace": 0,
        "FreeQuotaSpace": 0,
        "AssignedQuotaSpace": -1,
        "ReportedQuotaError": false,
        "ReportedQuotaWarning": false,
        "ParsedResult": "Success",
        "Interrupted": false,
        "Version": "2.4.1.2 (2.4.1.2_stable_2026-11-30)",
        "MessagesActualLength": 0,
        "WarningsActualLength": 0,
        "ErrorsActualLength": 0
      }
    },
    "RepairResults": null,
    "TestResults": {
      "MainOperation": "Test",
      "VerificationsActualLength": 3,
      "Verifications": [
        {
          "Key": "duplicati-20261206T091144Z.dlist.zip.aes",
          "Value": []
        },
        {
          "Key": "duplicati-i75839b39f24a47318fd77a73d14e8104.dindex.zip.aes",
          "Value": []
        },
        {
          "Key": "duplicati-b0dae8ad0fdf64b699511c3498b387c86.dblock.zip.aes",
          "Value": []
        }
      ],
      "ParsedResult": "Success",
      "Interrupted": false,
      "Version": "2.4.1.2 (2.4.1.2_stable_2026-11-30)",
      "EndTime": "2026-12-08T19:43:52.2283708Z",
      "BeginTime": "2026-12-08T19:43:48.6816159Z",
      "Duration": "00:00:03.5467549",
      "MessagesActualLength": 0,
      "WarningsActualLength": 0,
      "ErrorsActualLength": 0,
      "BackendStatistics": {
        "RemoteCalls": 5,
        "BytesUploaded": 0,
        "BytesDownloaded": 32283063,
        "FilesUploaded": 0,
        "FilesDownloaded": 3,
        "FilesDeleted": 0,
        "FoldersCreated": 0,
        "RetryAttempts": 0,
        "UnknownFileSize": 0,
        "UnknownFileCount": 0,
        "KnownFileCount": 6,
        "KnownFileSize": 53528366,
        "KnownFilesets": 2,
        "LastBackupDate": "2026-12-08T17:20:32+01:00",
        "BackupListCount": 2,
        "TotalQuotaSpace": 0,
        "FreeQuotaSpace": 0,
        "AssignedQuotaSpace": -1,
        "ReportedQuotaError": false,
        "ReportedQuotaWarning": false,
        "ParsedResult": "Success",
        "Interrupted": false,
        "Version": "2.4.1.2 (2.4.1.2_stable_2026-11-30)",
        "MessagesActualLength": 0,
        "WarningsActualLength": 0,
        "ErrorsActualLength": 0
      }
    },
    "LockResults": null,
    "RestoreTestResults": null,
    "RemoteSynchronizationResults": [],
    "ParsedResult": "Success",
    "Interrupted": false,
    "Version": "2.4.1.2 (2.4.1.2_stable_2026-11-30)",
    "EndTime": "2026-12-08T19:43:52.9128975Z",
    "BeginTime": "2026-12-08T19:43:47.3643669Z",
    "Duration": "00:00:05.5485306",
    "MessagesActualLength": 13,
    "WarningsActualLength": 0,
    "ErrorsActualLength": 0,
    "BackendStatistics": {
      "RemoteCalls": 5,
      "BytesUploaded": 0,
      "BytesDownloaded": 32283063,
      "FilesUploaded": 0,
      "FilesDownloaded": 3,
      "FilesDeleted": 0,
      "FoldersCreated": 0,
      "RetryAttempts": 0,
      "UnknownFileSize": 0,
      "UnknownFileCount": 0,
      "KnownFileCount": 6,
      "KnownFileSize": 53528366,
      "KnownFilesets": 2,
      "LastBackupDate": "2026-12-08T17:20:32+01:00",
      "BackupListCount": 2,
      "TotalQuotaSpace": 0,
      "FreeQuotaSpace": 0,
      "AssignedQuotaSpace": -1,
      "ReportedQuotaError": false,
      "ReportedQuotaWarning": false,
      "ParsedResult": "Success",
      "Interrupted": false,
      "Version": "2.4.1.2 (2.4.1.2_stable_2026-11-30)",
      "MessagesActualLength": 0,
      "WarningsActualLength": 0,
      "ErrorsActualLength": 0
    }
  },
  "Extra": {
    "OperationName": "Backup",
    "backup-name": "immediate",
    "backup-id": "DB-1",
    "machine-id": "f87a1ff88eec4f989b4b50279ab43f6c",
    "machine-name": "duplicati-c8596d8bc-spl68",
    "operating-system": "Linux",
    "installation-type": "linux-x64-cli.docker",
    "entry-assembly": "Duplicati.Server",
    "destination-type": "ssh",
    "next-scheduled-run": null,
    "update-channel": "Stable",
    "operating-system-detailed": "Debian GNU/Linux 13 (trixie)",
    "destination-host-suffix": null
  },
  "LogLines": [],
  "Exception": null
}'


post_webhook() {
  endpoint=$1
  printf 'Testing %s%s\n' "$base_url" "$endpoint"
  if curl --silent --show-error --fail \
    --header 'Content-Type: application/json' \
    --data "$payload" \
    --write-out '\nHTTP %{http_code}\n' \
    "$base_url$endpoint"; then
    :
  else
    status=1
  fi
}

post_duplicati() {
  endpoint=$1
  printf 'Testing %s%s\n' "$base_url" "$endpoint"
  if curl --silent --show-error --fail \
    --header 'Content-Type: application/json' \
    --data "$duplicatipayload" \
    --write-out '\nHTTP %{http_code}\n' \
    "$base_url$endpoint"; then
    :
  else
    status=1
  fi
}

check_healthz() {
  printf 'Testing %s/healthz\n' "$base_url"
  if curl --silent --show-error --fail \
    --write-out '\nHTTP %{http_code}\n' \
    "$base_url/healthz"; then
    :
  else
    status=1
  fi
}

check_metrics() {
  printf 'Testing %s/metrics\n' "$base_url"
  if curl --silent --show-error --fail \
    --write-out '\nHTTP %{http_code}\n' \
    "$base_url/metrics"; then
    :
  else
    status=1
  fi
}

check_healthz
post_webhook /webhook/nextcloud
post_webhook /webhook/email
post_duplicati /webhook/duplicati
post_webhook /webhook/test
check_metrics

exit "$status"
