#!/usr/bin/env bash
#
# Pruebas del servidor FTP seguro ftp.alejandro.test con un cliente FTP (curl).
# Se conecta por NOMBRE (resuelto con nuestro DNS) y valida el certificado TLS
# autofirmado contra ese nombre.
# Uso (desde el nodo ansible): ./test/ftp.sh
#
DNS="192.168.57.5"
DOMAIN="alejandro.test"
HOST="ftp.${DOMAIN}"
WWW="www.${DOMAIN}"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
fallos=0

ok()    { echo "[OK]    $*"; }
fallo() { echo "[FALLO] $*"; fallos=$((fallos + 1)); }

IP=$(dig @"$DNS" +short A "$HOST" | tail -n1)
[[ -n "$IP" ]] || { echo "[FALLO] ${HOST} no se resuelve"; exit 1; }
ok "${HOST} -> ${IP} (resuelto por ${DNS})"
RESOLVE=(--resolve "${HOST}:21:${IP}")

echo "== Servicio =="
# vsftpd responde por IPv4 en el puerto 21
banner=$(timeout 5 bash -c "exec 3<>/dev/tcp/${IP}/21 && read -r l <&3 && echo \"\$l\"" 2>/dev/null | tr -d '\r')
if grep -q '^220' <<<"$banner"; then
    ok "Puerto 21/tcp IPv4 abierto: $banner"
else
    fallo "No hay respuesta 220 en ${IP}:21"
fi
# En el servidor: sockets en escucha del puerto 21 y proceso que los atiende
escucha=$(cd ~ && ansible negocio -b -o -m ansible.builtin.command -a "ss -tlnpH sport = :21" 2>/dev/null)
if grep -q '0.0.0.0:21' <<<"$escucha" && ! grep -q '\[::\]:21' <<<"$escucha"; then
    ok "Escucha solo en IPv4 (0.0.0.0:21), no en [::]:21"
else
    fallo "Escucha inesperada: $escucha"
fi
if grep -q '"vsftpd"' <<<"$escucha" && ! grep -qE 'inetd' <<<"$escucha"; then
    ok "El puerto lo atiende el demonio vsftpd en modo independiente (sin inetd)"
else
    fallo "El puerto 21 no lo atiende vsftpd directamente"
fi

echo "== Certificado TLS (FTP explícito, AUTH TLS) =="
openssl s_client -starttls ftp -connect "${IP}:21" -servername "$HOST" </dev/null 2>/dev/null \
    | openssl x509 > "$TMP/servidor.crt" 2>/dev/null
if [[ -s "$TMP/servidor.crt" ]]; then
    openssl x509 -in "$TMP/servidor.crt" -noout -subject -issuer -enddate -ext subjectAltName | sed 's/^/        /'
    if openssl x509 -in "$TMP/servidor.crt" -noout -checkhost "$HOST" | grep -q 'does match'; then
        ok "El certificado presentado es válido para ${HOST}"
    else
        fallo "El certificado no corresponde a ${HOST}"
    fi
else
    fallo "No se ha podido obtener el certificado con AUTH TLS"
fi
# Confiamos explícitamente en el certificado autofirmado y verificamos el nombre
CURL=(curl -sS --max-time 15 "${RESOLVE[@]}" --ssl-reqd --cacert "$TMP/servidor.crt")

echo "== Accesos rechazados =="
if curl -sS --max-time 15 "${RESOLVE[@]}" --ssl-reqd --cacert "$TMP/servidor.crt" \
        -u anonymous:anonymous@example.com "ftp://${HOST}/" >/dev/null 2>&1; then
    fallo "El acceso anónimo se ha permitido"
else
    ok "Acceso anónimo rechazado"
fi
if "${CURL[@]}" -u vagrant:vagrant "ftp://${HOST}/" >/dev/null 2>&1; then
    fallo "Un usuario local NO autorizado (vagrant) ha podido entrar"
else
    ok "Usuario local no autorizado (vagrant) rechazado"
fi
if "${CURL[@]}" -u juan:incorrecta "ftp://${HOST}/" >/dev/null 2>&1; then
    fallo "juan ha entrado con una contraseña incorrecta"
else
    ok "juan con contraseña incorrecta rechazado"
fi
if curl -sS --max-time 15 "${RESOLVE[@]}" -u juan:juan "ftp://${HOST}/" >/dev/null 2>&1; then
    fallo "Se ha permitido iniciar sesión SIN cifrar"
else
    ok "Inicio de sesión sin TLS rechazado (force_local_logins_ssl)"
fi

echo "== juan: enjaulado en su home =="
pwd_juan=$("${CURL[@]}" -v -u juan:juan "ftp://${HOST}/" -Q PWD 2>&1 | grep -m1 '< 257' | tr -d '\r')
if grep -q '"/"' <<<"$pwd_juan"; then ok "juan entra y su directorio raíz es /  ($pwd_juan)"; else fallo "PWD de juan: $pwd_juan"; fi
if "${CURL[@]}" -u juan:juan "ftp://${HOST}//etc/" >/dev/null 2>&1; then
    fallo "juan puede salir de su directorio (ve /etc)"
else
    ok "juan no puede salir de su directorio (/etc no existe para él)"
fi
echo "prueba de juan $(date)" > "$TMP/juan.txt"
if "${CURL[@]}" -u juan:juan -T "$TMP/juan.txt" "ftp://${HOST}/prueba_juan.txt" && \
   "${CURL[@]}" -u juan:juan "ftp://${HOST}/prueba_juan.txt" | cmp -s - "$TMP/juan.txt"; then
    ok "juan sube y descarga un fichero en su home"
    "${CURL[@]}" -u juan:juan "ftp://${HOST}/" -Q "DELE prueba_juan.txt" >/dev/null 2>&1
else
    fallo "juan no puede subir ficheros a su home"
fi

echo "== ana: NO enjaulada, raíz FTP en /var/www/html =="
pwd_ana=$("${CURL[@]}" -v -u ana:ana "ftp://${HOST}/" -Q PWD 2>&1 | grep -m1 '< 257' | tr -d '\r')
if grep -q '"/var/www/html"' <<<"$pwd_ana"; then ok "ana entra en /var/www/html  ($pwd_ana)"; else fallo "PWD de ana: $pwd_ana"; fi
if "${CURL[@]}" -u ana:ana "ftp://${HOST}//etc/" 2>/dev/null | grep -q 'hostname'; then
    ok "ana puede acceder fuera de su directorio (lista /etc)"
else
    fallo "ana no puede salir de su directorio"
fi
marca="Subida por FTPS como ana - $(date +%s)"
cat > "$TMP/prueba_ftp.html" <<EOF
<!doctype html><html lang="es"><head><meta charset="utf-8"><title>Prueba FTP</title></head>
<body><h1>${marca}</h1></body></html>
EOF
if "${CURL[@]}" -u ana:ana -T "$TMP/prueba_ftp.html" "ftp://${HOST}/prueba_ftp.html"; then
    ok "ana sube prueba_ftp.html por FTP seguro"
else
    fallo "ana no ha podido subir la página"
fi
WIP=$(dig @"$DNS" +short A "$WWW" | tail -n1)
if curl -sS --resolve "${WWW}:80:${WIP}" "http://${WWW}/prueba_ftp.html" | grep -q "$marca"; then
    ok "Apache sirve la página subida: http://${WWW}/prueba_ftp.html"
else
    fallo "Apache no sirve la página subida por ana"
fi
"${CURL[@]}" -u ana:ana "ftp://${HOST}/" -Q "DELE prueba_ftp.html" >/dev/null 2>&1

echo
if (( fallos == 0 )); then
    echo "Todas las pruebas FTP han terminado correctamente."
else
    echo "${fallos} prueba(s) FTP han fallado."
fi
exit "$fallos"
