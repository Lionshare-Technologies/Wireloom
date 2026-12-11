#!/bin/sh

for filename in ~/Library/Logs/DiagnosticReports/Wireloom*.crash; do
    cat $filename
done