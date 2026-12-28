#!/usr/bin/env bash
# Prépare l'extension safeupdate (celle de Supabase) et PostgREST (son serveur d'API). À charger avec « . outils_api.sh ».
L="$(pg_config --pkglibdir)/safeupdate.so"; O="${OUTILS:-/tmp/outils-api}"; mkdir -p "$O"
if [ ! -f "$L" ]; then ( cd "$O" && rm -rf pg-safeupdate && git clone -q --depth 1 -b 1.5 https://github.com/eradman/pg-safeupdate.git && cd pg-safeupdate && make -s && make -s install ) >/dev/null 2>&1 || { echo "safeupdate indisponible : installez postgresql-server-dev, make et gcc"; exit 1; }; fi
if [ ! -x "$O/postgrest" ]; then V=v12.2.12; curl -sSfL "https://github.com/PostgREST/postgrest/releases/download/$V/postgrest-$V-linux-static-x86-64.tar.xz" | tar xJ -C "$O"; fi
