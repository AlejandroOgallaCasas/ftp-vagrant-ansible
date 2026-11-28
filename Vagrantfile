# -*- mode: ruby -*-
# vi: set ft=ruby :
#
# Tres máquinas en la red privada 192.168.57.0/24:
#   dns      -> dns.alejandro.test      192.168.57.5  (BIND9)
#   negocio  -> negocio.alejandro.test  192.168.57.7  (Apache + vsftpd con TLS)
#   ansible  -> ansible.alejandro.test  192.168.57.6  (nodo de control de Ansible)
#
# El nodo ansible se define el último: necesita que las claves privadas de
# dns y negocio existan ya en .vagrant/ para poder conectarse a ellas.

Vagrant.configure("2") do |config|
  config.vm.box = "debian/bookworm64"

  config.vm.provider "virtualbox" do |vb|
    vb.memory = 512
    vb.cpus = 1
  end

  config.vm.define "dns" do |dns|
    dns.vm.hostname = "dns.alejandro.test"
    dns.vm.network "private_network", ip: "192.168.57.5"
  end

  config.vm.define "negocio" do |negocio|
    negocio.vm.hostname = "negocio.alejandro.test"
    negocio.vm.network "private_network", ip: "192.168.57.7"
  end

  config.vm.define "ansible" do |ansible|
    ansible.vm.hostname = "ansible.alejandro.test"
    ansible.vm.network "private_network", ip: "192.168.57.6"
    ansible.vm.provision "shell", path: "script/ansible.sh"
  end
end
