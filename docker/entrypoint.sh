#!/bin/sh
set -eu

load_secret() {
    name=$1
    case "$name" in
        DATABASE_URL) file=${DATABASE_URL_FILE:-}; current=${DATABASE_URL:-} ;;
        SUKI_INTEGRITY_KEY) file=${SUKI_INTEGRITY_KEY_FILE:-}; current=${SUKI_INTEGRITY_KEY:-} ;;
        DATA_ENCRYPTION_KEY) file=${DATA_ENCRYPTION_KEY_FILE:-}; current=${DATA_ENCRYPTION_KEY:-} ;;
        SESSION_SIGNING_KEY) file=${SESSION_SIGNING_KEY_FILE:-}; current=${SESSION_SIGNING_KEY:-} ;;
        GOOGLE_MAPS_API_KEY) file=${GOOGLE_MAPS_API_KEY_FILE:-}; current=${GOOGLE_MAPS_API_KEY:-} ;;
        R2_ACCESS_KEY_ID) file=${R2_ACCESS_KEY_ID_FILE:-}; current=${R2_ACCESS_KEY_ID:-} ;;
        R2_SECRET_ACCESS_KEY) file=${R2_SECRET_ACCESS_KEY_FILE:-}; current=${R2_SECRET_ACCESS_KEY:-} ;;
        *) echo "Unsupported secret name" >&2; exit 1 ;;
    esac

    if [ -n "$file" ]; then
        if [ -n "$current" ]; then
            echo "Set either ${name} or ${name}_FILE, not both" >&2
            exit 1
        fi
        if [ ! -r "$file" ]; then
            echo "Configured secret file for ${name} is not readable" >&2
            exit 1
        fi
        value=$(cat "$file") || {
            echo "Could not read secret file for ${name}" >&2
            exit 1
        }
        if [ -z "$value" ]; then
            echo "Secret file for ${name} is empty" >&2
            exit 1
        fi
        export "${name}=${value}"
    fi
}

load_secret DATABASE_URL
load_secret SUKI_INTEGRITY_KEY
load_secret DATA_ENCRYPTION_KEY
load_secret SESSION_SIGNING_KEY
load_secret GOOGLE_MAPS_API_KEY
load_secret R2_ACCESS_KEY_ID
load_secret R2_SECRET_ACCESS_KEY

exec "$@"
