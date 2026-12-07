#!/bin/bash
# Replacement for upstream's puttftp: uploads a file to a controller via TFTP.
# Usage: puttftp <host> <local file> <remote file>
#
# The gateway judges the upload by this script's output: it fails if the output contains
# "error", and succeeds only if it contains "sent". Upstream uses netkit's tftp, which prints
# "Sent N bytes ..."; tftp-hpa only prints that in verbose mode.
exec tftp -v -m binary "$1" -c put "$2" "$3"
