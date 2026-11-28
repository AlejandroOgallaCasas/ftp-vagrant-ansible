#!/usr/bin/env bash
#
# Prueba con curl de la página web de www.alejandro.test
# El nombre se resuelve con nuestro DNS (192.168.57.5), no con /etc/hosts.
# Uso (desde el nodo ansible): ./test/web.sh
#
DNS="192.168.57.5"
HOST="www.alejandro.test"

IP=$(dig @"$DNS" +short A "$HOST" | tail -n1)
if [[ -z "$IP" ]]; then
    echo "[FALLO] ${HOST} no se resuelve en ${DNS}"
    exit 1
fi
echo "[OK]    ${HOST} -> ${IP}"

respuesta=$(curl -sS --resolve "${HOST}:80:${IP}" -w '\n%{http_code}' "http://${HOST}/")
codigo=$(tail -n1 <<<"$respuesta")
cuerpo=$(sed '$d' <<<"$respuesta")

if [[ "$codigo" == "200" ]] && grep -q "Servidor web de alejandro.test" <<<"$cuerpo"; then
    echo "[OK]    http://${HOST}/ responde ${codigo} con la página de prueba"
    grep -o '<h1>.*</h1>' <<<"$cuerpo"
    exit 0
else
    echo "[FALLO] http://${HOST}/ respondió ${codigo}"
    echo "$cuerpo"
    exit 1
fi
