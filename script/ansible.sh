#!/usr/bin/env bash
#
# Configura el servidor como un nodo de control de Ansible
#
set -xeu

# El aprovisionador shell de Vagrant se ejecuta como root; trabajamos en el
# home de vagrant, que es donde luego usaremos ansible con `vagrant ssh ansible`
cd /home/vagrant

# Instalar ansible y las herramientas de prueba (dig, curl, lftp, openssl)
apt-get update
apt-get install -y ansible ansible-lint whois dnsutils curl lftp openssl

#
# Copia clave privada de Vagrant para conectarse a las MVs
#
# Para evitar problemas con Windows y los permisos, en lugar de utilizar las
# claves privadas compartidas en /vagrant/.vagrant/... copiamos las claves
# privadas dentro de la MV `ansible` y establecemos los permisos adecuados
#
mkdir -p ./private_keys
cp -vf /vagrant/.vagrant/machines/dns/virtualbox/private_key ./private_keys/dns.key.rsa
cp -vf /vagrant/.vagrant/machines/negocio/virtualbox/private_key ./private_keys/negocio.key.rsa
chown -R vagrant:vagrant ./private_keys
chmod 700 ./private_keys
chmod 600 ./private_keys/*

# Copiar ficheros de ansible, playbooks y pruebas
cp -vf /vagrant/ansible.cfg .
cp -vf /vagrant/inventory.yml .
cp -vf /vagrant/requirements.yml .
rm -rf ./dns ./web ./ftp ./test
cp -vrf /vagrant/dns .
cp -vrf /vagrant/web .
cp -vrf /vagrant/ftp .
cp -vrf /vagrant/test .
# Si el repositorio se clonó en Windows, los scripts pueden traer fines de línea CRLF
sed -i 's/\r$//' ./test/*.sh
chmod +x ./test/*.sh
chown vagrant:vagrant ./ansible.cfg ./inventory.yml ./requirements.yml
chown -R vagrant:vagrant ./{dns,web,ftp,test}

# Copiar contraseña del vault (vault_pass.txt NO está en el repositorio: .gitignore)
cp -vf /vagrant/vault_pass.txt ./.vault_pass.txt
sed -i 's/\r$//' ./.vault_pass.txt
chown vagrant:vagrant ./.vault_pass.txt
chmod 600 ./.vault_pass.txt

# A partir de aquí ejecutamos como el usuario vagrant para que las colecciones
# se instalen en ~/.ansible y ansible lea el ansible.cfg de este directorio
# Instalar dependencias de Ansible
sudo -u vagrant -H ansible-galaxy collection install -r requirements.yml

# Provisionar con Ansible
sudo -u vagrant -H ansible-playbook dns/dns.yml
sudo -u vagrant -H ansible-playbook web/web.yml
sudo -u vagrant -H ansible-playbook ftp/ftp.yml --vault-password-file ./.vault_pass.txt
