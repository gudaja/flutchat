#!/bin/sh
# Sterowanie emulatorem: ./ctl.sh '{"end":"<callId>"}'
curl -s -X POST -H 'content-type: application/json' http://127.0.0.1:3299/f14-control -d "$1" | cut -c1-200; echo
