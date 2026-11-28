#!/usr/bin/env bash
#
# Pruebas de los registros DNS de alejandro.test contra dns.alejandro.test
# Uso (desde el nodo ansible): ./test/dns.sh [servidor]
#
DNS="${1:-192.168.57.5}"
DOMAIN="alejandro.test"
fallos=0

comprobar() {
    local tipo="$1" nombre="$2" esperado="$3"
    local obtenido
    obtenido=$(dig @"$DNS" +short "$tipo" "$nombre" | tail -n1)
    if [[ "$obtenido" == "$esperado" ]]; then
        printf '[OK]    %-6s %-32s -> %s\n' "$tipo" "$nombre" "$obtenido"
    else
        printf '[FALLO] %-6s %-32s -> "%s" (esperado "%s")\n' "$tipo" "$nombre" "$obtenido" "$esperado"
        fallos=$((fallos + 1))
    fi
}

echo "== Zona directa ${DOMAIN} (servidor ${DNS}) =="
soa=$(dig @"$DNS" +short SOA "$DOMAIN" | awk '{print $1, $2}')
if [[ "$soa" == "dns.${DOMAIN}. admin.${DOMAIN}." ]]; then
    printf '[OK]    %-6s %-32s -> %s\n' SOA "$DOMAIN" "$soa"
else
    printf '[FALLO] %-6s %-32s -> "%s"\n' SOA "$DOMAIN" "$soa"
    fallos=$((fallos + 1))
fi
comprobar NS    "${DOMAIN}"           "dns.${DOMAIN}."
comprobar A     "dns.${DOMAIN}"       "192.168.57.5"
comprobar A     "ansible.${DOMAIN}"   "192.168.57.6"
comprobar A     "negocio.${DOMAIN}"   "192.168.57.7"
comprobar CNAME "www.${DOMAIN}"       "negocio.${DOMAIN}."
comprobar CNAME "ftp.${DOMAIN}"       "negocio.${DOMAIN}."
# Los alias deben acabar resolviendo a la IP de negocio
comprobar A     "www.${DOMAIN}"       "192.168.57.7"
comprobar A     "ftp.${DOMAIN}"       "192.168.57.7"

echo "== Zona inversa 57.168.192.in-addr.arpa =="
comprobar PTR   "5.57.168.192.in-addr.arpa" "dns.${DOMAIN}."
comprobar PTR   "6.57.168.192.in-addr.arpa" "ansible.${DOMAIN}."
comprobar PTR   "7.57.168.192.in-addr.arpa" "negocio.${DOMAIN}."

echo "== Recursión para la red privada =="
if [[ -n "$(dig @"$DNS" +short A debian.org)" ]]; then
    echo "[OK]    debian.org se resuelve mediante recursión"
else
    echo "[AVISO] debian.org no se resuelve (¿sin salida a Internet?)"
fi

echo
if (( fallos == 0 )); then
    echo "Todas las pruebas DNS han terminado correctamente."
else
    echo "${fallos} prueba(s) DNS han fallado."
fi
exit "$fallos"
