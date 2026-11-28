# FTP con Vagrant y Ansible como nodo controlador

- **Autor:** Alejandro Ogalla Casas
- **Repositorio:** <https://github.com/AlejandroOgallaCasas/ftp-vagrant-ansible>
- **Dominio de la práctica:** `alejandro.test`

## Objetivo

Desplegar de forma automatizada y reproducible una pequeña infraestructura con tres máquinas virtuales Debian 12 (Bookworm) en la red privada `192.168.57.0/24`:

| Máquina | Nombre | IP | Servicio |
|---|---|---|---|
| `dns` | `dns.alejandro.test` | 192.168.57.5 | Servidor DNS (BIND9) con zona directa e inversa |
| `ansible` | `ansible.alejandro.test` | 192.168.57.6 | Nodo de control de Ansible: provisiona a las otras dos |
| `negocio` | `negocio.alejandro.test` | 192.168.57.7 | Servidor web Apache (`www`) y FTP seguro vsftpd (`ftp`) |

Vagrant solo crea las máquinas. La configuración de los servicios la hace **Ansible desde la máquina `ansible`**, no desde el anfitrión:

- **DNS:** registros A de `dns`, `ansible` y `negocio`, CNAME `www` y `ftp` → `negocio`, y PTR de la zona inversa. Solo se ofrece recursión a la red privada.
- **Web:** Apache publica `/var/www/html` en `http://www.alejandro.test`.
- **FTP:** vsftpd en modo independiente, solo IPv4, sin acceso anónimo, solo los usuarios locales `juan` y `ana`, FTP explícito sobre TLS (FTPES) obligatorio con un certificado autofirmado. `juan` queda enjaulado en su home; `ana` no está enjaulada, entra directamente en `/var/www/html` y puede publicar páginas web.

## Herramientas utilizadas

- **Git** y **GitHub** (repositorio, issues y GitHub Projects): control de versiones y gestión de tareas.
- **Vagrant** con **VirtualBox**: infraestructura como código, caja `debian/bookworm64`.
- **Ansible** (`ansible-core`, `ansible-lint`, `ansible-vault`) y la colección **community.crypto**: provisionamiento.
- **BIND9**: servidor DNS.
- **Apache2**: servidor web.
- **vsftpd** + **OpenSSL**: servidor FTP seguro.
- **dig**, **curl** y **FileZilla**: pruebas.

## Estructura

```
├── LICENSE                 # Licencia MIT
├── README.md
├── Vagrantfile             # Las 3 MVs (dns, negocio, ansible)
├── ansible.cfg             # Opciones comunes de Ansible
├── inventory.yml           # Inventario YAML (dns y negocio)
├── requirements.yml        # Colecciones de Ansible Galaxy (community.crypto)
├── script/ansible.sh       # Prepara el nodo de control y lanza los playbooks
├── dns/
│   ├── dns.yml             # Playbook BIND9
│   └── files/              # named.conf.options, named.conf.local, db.alejandro.test, db.192.168.57
├── web/
│   ├── web.yml             # Playbook Apache2
│   └── files/index.html
├── ftp/
│   ├── ftp.yml             # Playbook vsftpd, usuarios, permisos y certificado TLS
│   ├── files/
│   │   ├── vsftpd.conf
│   │   ├── vsftpd.chroot_list   # usuarios NO enjaulados (ana)
│   │   ├── vsftpd.user_list     # usuarios autorizados (juan, ana)
│   │   └── user_conf/ana        # local_root=/var/www/html
│   └── vars/
│       ├── vault.yml            # Hashes SHA-512 cifrados con Ansible Vault
│       └── vault.yml.example    # Plantilla sin cifrar
└── test/
    ├── dns.sh              # Pruebas de registros directos e inversos
    ├── web.sh              # Prueba con curl de la web
    └── ftp.sh              # Pruebas del FTP: accesos, chroot, TLS y subida
```

## Puesta en marcha

### Requisitos

- VirtualBox 7 y Vagrant 2.4 (probado con VirtualBox 7.2.4 y Vagrant 2.4.9 en Windows 11).
- Caja `debian/bookworm64` (se descarga sola en el primer `vagrant up`).
- Conexión a Internet (las MVs instalan paquetes y la colección `community.crypto`).

### Pasos

1. Clonar el repositorio:

   ```bash
   git clone https://github.com/AlejandroOgallaCasas/ftp-vagrant-ansible.git
   cd ftp-vagrant-ansible
   ```

2. Crear el fichero con la contraseña maestra de Ansible Vault (**no está en el repositorio**, la comparte el autor por otro canal):

   ```bash
   echo daw > vault_pass.txt
   ```

3. Levantar las máquinas. El orden importa y ya está resuelto en el `Vagrantfile`: primero `dns` y `negocio`, y por último `ansible`, cuyo script copia las claves privadas, instala Ansible y ejecuta los tres playbooks:

   ```bash
   vagrant up
   vagrant status     # dns, negocio y ansible en estado running
   ```

4. Comprobar desde el nodo de control:

   ```bash
   vagrant ssh ansible
   ansible-inventory --graph
   ansible all -m ping
   ansible all -b -a "uptime"
   ./test/dns.sh
   ./test/web.sh
   ./test/ftp.sh
   ANSIBLE_VAULT_PASSWORD_FILE=.vault_pass.txt ansible-lint dns/dns.yml web/web.yml ftp/ftp.yml
   ```

5. Para volver a aplicar los playbooks después de un cambio:

   ```bash
   vagrant provision ansible
   # o, dentro del nodo:
   ansible-playbook dns/dns.yml
   ansible-playbook web/web.yml
   ansible-playbook ftp/ftp.yml --vault-password-file ./.vault_pass.txt   # o --ask-vault-pass
   ```

### Usar el DNS desde el anfitrión (Windows)

Para abrir `http://www.alejandro.test` en el navegador o conectar con `ftp.alejandro.test` desde FileZilla, el anfitrión tiene que usar nuestro DNS. En *Configuración → Red e Internet → Cambiar opciones del adaptador*, en el adaptador **VirtualBox Host-Only** de la red `192.168.57.1`, poner como DNS preferido `192.168.57.5`. En PowerShell como administrador:

```powershell
Get-NetIPAddress -IPAddress 192.168.57.1 | Set-DnsClientServerAddress -ServerAddresses 192.168.57.5
Add-DnsClientNrptRule -Namespace ".alejandro.test" -NameServers 192.168.57.5
Clear-DnsClientCache
Resolve-DnsName www.alejandro.test
```

La regla NRPT hace que Windows pregunte a `192.168.57.5` solo por los nombres `*.alejandro.test`, aunque el adaptador principal tenga otro DNS. Para quitarla al terminar:

```powershell
Get-DnsClientNrptRule | Where-Object Namespace -eq ".alejandro.test" | Remove-DnsClientNrptRule -Force
```

> Si el navegador usa "DNS seguro" (DoH), puede saltarse el DNS del sistema: desactívalo o prueba con `curl.exe http://www.alejandro.test`.

### Probar con FileZilla

*Archivo → Gestor de sitios → Nuevo sitio*:

- **Protocolo:** FTP · **Servidor:** `ftp.alejandro.test` (por nombre, no por IP) · **Puerto:** 21
- **Cifrado:** *Requiere FTP explícito sobre TLS*
- **Modo de acceso:** Normal · **Usuario:** `ana` / **Contraseña:** `ana` (o `juan` / `juan`)

Al conectar FileZilla muestra el certificado autofirmado (`CN=ftp.alejandro.test`); aceptarlo. `ana` entra en `/var/www/html` y puede subir un `index.html` modificado, que se ve después en `http://www.alejandro.test/`. `juan` ve como raíz `/` su propio home y no puede salir de él.

## Decisiones de configuración

### ansible.cfg

- `remote_user = vagrant`: es el usuario de las cajas de Vagrant (campo `User` de `vagrant ssh-config`).
- La clave de cada máquina es la que muestra `vagrant ssh-config` en `IdentityFile`. Vagrant sustituye la *clave insegura* pública por una clave propia de cada MV; `script/ansible.sh` la copia a `~/private_keys/` en el nodo `ansible` con permisos `600` (en la carpeta compartida de Windows no se pueden ajustar los permisos y SSH la rechazaría). No se sube al repositorio.
- `host_key_checking = False`: no se comprueba la huella SSH de los servidores; evita la pregunta de la primera conexión y los errores al recrear las MVs con la misma IP. **No** afecta a la validación de certificados TLS. Solo es aceptable en este laboratorio.

### vsftpd.conf

| Requisito | Opciones |
|---|---|
| Modo independiente (sin inetd) | `listen=YES` |
| Solo IPv4 | `listen_ipv6=NO`, `listen_address=0.0.0.0` |
| Sin anónimo | `anonymous_enable=NO` |
| Solo usuarios locales autorizados | `local_enable=YES`, `userlist_enable=YES`, `userlist_deny=NO`, `userlist_file=/etc/vsftpd.user_list` |
| Escritura | `write_enable=YES`, `local_umask=002`, `file_open_mode=0666` (ficheros `0664`) |
| Enjaular salvo a ana | `chroot_local_user=YES`, `chroot_list_enable=YES`, `chroot_list_file=/etc/vsftpd.chroot_list` |
| Raíz FTP de ana | `user_config_dir=/etc/vsftpd/user_conf` → `local_root=/var/www/html` |
| Chroot escribible | `allow_writeable_chroot=YES` (vsftpd ≥ 2.3.5 se niega a enjaular en un directorio escribible) |
| TLS | `ssl_enable=YES`, `force_local_logins_ssl=YES`, `force_local_data_ssl=YES`, `ssl_tlsv1=YES`, `ssl_sslv2=NO`, `ssl_sslv3=NO` |
| Certificado | `rsa_cert_file=/etc/ssl/alejandro/vsftpd.crt`, `rsa_private_key_file=/etc/ssl/alejandro/vsftpd.key` |

### Permisos para que ana publique

`/var/www/html` pertenece a `root:webpublish` con modo `2775`. `ana` está en `webpublish`; el bit *setgid* hace que lo que suba herede el grupo y, con `local_umask=002`, los ficheros quedan `0664`: Apache (otros) los lee pero no los modifica.

### Contraseñas y Ansible Vault

Los hashes SHA-512-crypt (`$6$…`) de `juan` y `ana` están en `ftp/vars/vault.yml`, cifrado con Ansible Vault (contraseña maestra en `vault_pass.txt`, ignorado por git). Para cambiarlos:

```bash
mkpasswd --method=sha-512          # pide la contraseña sin dejarla en el historial
ansible-vault edit ftp/vars/vault.yml --vault-password-file ./.vault_pass.txt
```

## Ventajas de Ansible frente a scripts de Vagrant

Un script de shell describe los pasos uno detrás de otro y tiene que comprobar por sí mismo si algo ya está hecho. Los módulos de Ansible describen el **estado deseado** (paquete instalado, fichero con este contenido, servicio activo) y solo cambian lo necesario, por lo que repetir un playbook es seguro (idempotencia). Además los playbooks se organizan por servicio, se reutilizan sobre los equipos del inventario, se validan (`ansible-lint`, `--syntax-check`) y los *handlers* reinician un servicio solo si su configuración ha cambiado.

## Capturas

Las capturas de las pruebas con el cliente FTP están en [docs/CAPTURAS.md](docs/CAPTURAS.md) (también en [PDF](docs/Capturas_FTP_Vagrant_Ansible.pdf)).

## Licencia

Este proyecto se distribuye bajo la licencia [MIT](LICENSE).
