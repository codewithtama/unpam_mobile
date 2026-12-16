import 'package:flutter/material.dart';

class NetworkLabTemplate {
  const NetworkLabTemplate({
    required this.id,
    required this.title,
    required this.description,
    required this.spec,
  });

  final String id;
  final String title;
  final String description;
  final Map<String, dynamic> spec;
}

class NetworkLabDeviceTypeInfo {
  const NetworkLabDeviceTypeInfo({
    required this.type,
    required this.label,
    required this.icon,
    required this.defaultPorts,
  });

  final String type;
  final String label;
  final IconData icon;
  final List<String> defaultPorts;
}

typedef NetworkLabLocalValidation = ({
  List<String> errors,
  Map<String, List<String>> deviceErrors,
  Map<int, List<String>> linkErrors,
});

class NetworkLabTemplates {
  static const List<NetworkLabDeviceTypeInfo> deviceTypes = [
    NetworkLabDeviceTypeInfo(
      type: 'router',
      label: 'Router',
      icon: Icons.router_rounded,
      defaultPorts: [
        'GigabitEthernet0/0',
        'GigabitEthernet0/1',
        'GigabitEthernet0/2',
        'Serial0/0/0',
      ],
    ),
    NetworkLabDeviceTypeInfo(
      type: 'switch',
      label: 'Switch',
      icon: Icons.device_hub_rounded,
      defaultPorts: [
        'FastEthernet0/1',
        'FastEthernet0/2',
        'FastEthernet0/3',
        'FastEthernet0/4',
        'GigabitEthernet0/1',
        'GigabitEthernet0/2',
      ],
    ),
    NetworkLabDeviceTypeInfo(
      type: 'multilayer_switch',
      label: 'Multilayer Switch',
      icon: Icons.dns_rounded,
      defaultPorts: [
        'GigabitEthernet1/0/1',
        'GigabitEthernet1/0/2',
        'GigabitEthernet1/0/3',
        'GigabitEthernet1/0/4',
      ],
    ),
    NetworkLabDeviceTypeInfo(
      type: 'pc',
      label: 'PC',
      icon: Icons.computer_rounded,
      defaultPorts: ['FastEthernet0'],
    ),
    NetworkLabDeviceTypeInfo(
      type: 'laptop',
      label: 'Laptop',
      icon: Icons.laptop_mac_rounded,
      defaultPorts: ['FastEthernet0', 'Wireless0'],
    ),
    NetworkLabDeviceTypeInfo(
      type: 'server',
      label: 'Server',
      icon: Icons.storage_rounded,
      defaultPorts: ['FastEthernet0', 'GigabitEthernet0'],
    ),
    NetworkLabDeviceTypeInfo(
      type: 'firewall',
      label: 'Firewall',
      icon: Icons.security_rounded,
      defaultPorts: ['GigabitEthernet1/1', 'GigabitEthernet1/2', 'GigabitEthernet1/3'],
    ),
    NetworkLabDeviceTypeInfo(
      type: 'access_point',
      label: 'Access Point',
      icon: Icons.wifi_rounded,
      defaultPorts: ['Port 0', 'Port 1'],
    ),
    NetworkLabDeviceTypeInfo(
      type: 'cloud',
      label: 'Cloud / Internet',
      icon: Icons.cloud_outlined,
      defaultPorts: ['Ethernet6', 'Serial0'],
    ),
  ];

  static NetworkLabDeviceTypeInfo infoFor(String type) {
    final norm = type.trim().toLowerCase();
    return deviceTypes.firstWhere(
      (d) => d.type == norm,
      orElse: () => deviceTypes.first,
    );
  }

  static final List<NetworkLabTemplate> all = [
    const NetworkLabTemplate(
      id: 'basic_lan',
      title: 'Router + Switch + 2 PC',
      description: 'Topologi LAN dasar 1 subnet dengan gateway router.',
      spec: {
        'devices': [
          {'name': 'R1', 'type': 'router', 'x': 450, 'y': 120, 'ip': '192.168.10.1', 'subnet': '255.255.255.0'},
          {'name': 'SW1', 'type': 'switch', 'x': 450, 'y': 260},
          {'name': 'PC1', 'type': 'pc', 'x': 280, 'y': 420, 'ip': '192.168.10.10', 'subnet': '255.255.255.0', 'gateway': '192.168.10.1'},
          {'name': 'PC2', 'type': 'pc', 'x': 620, 'y': 420, 'ip': '192.168.10.11', 'subnet': '255.255.255.0', 'gateway': '192.168.10.1'},
        ],
        'links': [
          {'a': 'R1', 'a_port': 'GigabitEthernet0/0', 'b': 'SW1', 'b_port': 'GigabitEthernet0/1'},
          {'a': 'SW1', 'a_port': 'FastEthernet0/1', 'b': 'PC1', 'b_port': 'FastEthernet0'},
          {'a': 'SW1', 'a_port': 'FastEthernet0/2', 'b': 'PC2', 'b_port': 'FastEthernet0'},
        ],
      },
    ),
    const NetworkLabTemplate(
      id: 'vlan_roas',
      title: 'VLAN & Inter-VLAN Routing',
      description: 'Router-on-a-stick dengan VLAN 10 (Staff) & VLAN 20 (Mahasiswa).',
      spec: {
        'devices': [
          {'name': 'R1', 'type': 'router', 'x': 450, 'y': 110, 'config': {'roas': true}},
          {'name': 'SW1', 'type': 'switch', 'x': 450, 'y': 250},
          {'name': 'PC-VLAN10', 'type': 'pc', 'x': 260, 'y': 420, 'ip': '192.168.10.10', 'subnet': '255.255.255.0', 'gateway': '192.168.10.1', 'vlan': 10},
          {'name': 'PC-VLAN20', 'type': 'pc', 'x': 640, 'y': 420, 'ip': '192.168.20.10', 'subnet': '255.255.255.0', 'gateway': '192.168.20.1', 'vlan': 20},
        ],
        'links': [
          {'a': 'R1', 'a_port': 'GigabitEthernet0/0', 'b': 'SW1', 'b_port': 'GigabitEthernet0/1'},
          {'a': 'SW1', 'a_port': 'FastEthernet0/1', 'b': 'PC-VLAN10', 'b_port': 'FastEthernet0'},
          {'a': 'SW1', 'a_port': 'FastEthernet0/2', 'b': 'PC-VLAN20', 'b_port': 'FastEthernet0'},
        ],
      },
    ),
    const NetworkLabTemplate(
      id: 'app_services',
      title: 'DHCP, DNS, Web, FTP, Mail',
      description: 'Server layanan jaringan terpusat melayani klien LAN.',
      spec: {
        'devices': [
          {'name': 'R1', 'type': 'router', 'x': 450, 'y': 110, 'ip': '10.10.1.1', 'subnet': '255.255.255.0'},
          {'name': 'SW1', 'type': 'switch', 'x': 450, 'y': 250},
          {'name': 'SRV-SERVICES', 'type': 'server', 'x': 230, 'y': 420, 'ip': '10.10.1.10', 'subnet': '255.255.255.0', 'gateway': '10.10.1.1', 'config': {'services': ['dhcp', 'dns', 'http', 'ftp', 'smtp']}},
          {'name': 'PC1', 'type': 'pc', 'x': 470, 'y': 420, 'ip': '10.10.1.20', 'subnet': '255.255.255.0', 'gateway': '10.10.1.1'},
          {'name': 'LAPTOP1', 'type': 'laptop', 'x': 690, 'y': 420, 'ip': '10.10.1.21', 'subnet': '255.255.255.0', 'gateway': '10.10.1.1'},
        ],
        'links': [
          {'a': 'R1', 'a_port': 'GigabitEthernet0/0', 'b': 'SW1', 'b_port': 'GigabitEthernet0/1'},
          {'a': 'SW1', 'a_port': 'FastEthernet0/1', 'b': 'SRV-SERVICES', 'b_port': 'FastEthernet0'},
          {'a': 'SW1', 'a_port': 'FastEthernet0/2', 'b': 'PC1', 'b_port': 'FastEthernet0'},
          {'a': 'SW1', 'a_port': 'FastEthernet0/3', 'b': 'LAPTOP1', 'b_port': 'FastEthernet0'},
        ],
      },
    ),
    const NetworkLabTemplate(
      id: 'dmz_firewall',
      title: 'DMZ & Firewall',
      description: 'Zona Internet, DMZ Web Server, dan LAN internal terisolasi firewall.',
      spec: {
        'devices': [
          {'name': 'INTERNET', 'type': 'cloud', 'x': 450, 'y': 80},
          {'name': 'FW1', 'type': 'firewall', 'x': 450, 'y': 210, 'ip': '172.16.0.1', 'subnet': '255.255.255.0'},
          {'name': 'SRV-DMZ', 'type': 'server', 'x': 220, 'y': 360, 'ip': '172.16.10.10', 'subnet': '255.255.255.0', 'gateway': '172.16.10.1'},
          {'name': 'SW-LAN', 'type': 'switch', 'x': 650, 'y': 310},
          {'name': 'PC-INTERNAL', 'type': 'pc', 'x': 650, 'y': 450, 'ip': '192.168.50.10', 'subnet': '255.255.255.0', 'gateway': '192.168.50.1'},
        ],
        'links': [
          {'a': 'INTERNET', 'a_port': 'Ethernet6', 'b': 'FW1', 'b_port': 'GigabitEthernet1/1'},
          {'a': 'FW1', 'a_port': 'GigabitEthernet1/2', 'b': 'SRV-DMZ', 'b_port': 'FastEthernet0'},
          {'a': 'FW1', 'a_port': 'GigabitEthernet1/3', 'b': 'SW-LAN', 'b_port': 'GigabitEthernet0/1'},
          {'a': 'SW-LAN', 'a_port': 'FastEthernet0/1', 'b': 'PC-INTERNAL', 'b_port': 'FastEthernet0'},
        ],
      },
    ),
    const NetworkLabTemplate(
      id: 'dual_isp',
      title: 'Dual ISP & Failover',
      description: 'Redundansi 2 ISP dengan router edge & switch distribusi.',
      spec: {
        'devices': [
          {'name': 'ISP-A', 'type': 'cloud', 'x': 260, 'y': 90},
          {'name': 'ISP-B', 'type': 'cloud', 'x': 640, 'y': 90},
          {'name': 'R-EDGE', 'type': 'router', 'x': 450, 'y': 220, 'ip': '10.20.0.1', 'subnet': '255.255.255.0'},
          {'name': 'SW-CORE', 'type': 'switch', 'x': 450, 'y': 350},
          {'name': 'PC-USER', 'type': 'pc', 'x': 450, 'y': 480, 'ip': '10.20.0.10', 'subnet': '255.255.255.0', 'gateway': '10.20.0.1'},
        ],
        'links': [
          {'a': 'ISP-A', 'a_port': 'Ethernet6', 'b': 'R-EDGE', 'b_port': 'GigabitEthernet0/0'},
          {'a': 'ISP-B', 'a_port': 'Ethernet6', 'b': 'R-EDGE', 'b_port': 'GigabitEthernet0/1'},
          {'a': 'R-EDGE', 'a_port': 'GigabitEthernet0/2', 'b': 'SW-CORE', 'b_port': 'GigabitEthernet0/1'},
          {'a': 'SW-CORE', 'a_port': 'FastEthernet0/1', 'b': 'PC-USER', 'b_port': 'FastEthernet0'},
        ],
      },
    ),
    const NetworkLabTemplate(
      id: 'enterprise_campus',
      title: 'Enterprise Campus',
      description: 'Core Multilayer Switch, Firewall, Server, Access Point, & PC.',
      spec: {
        'devices': [
          {'name': 'FW-EDGE', 'type': 'firewall', 'x': 450, 'y': 90, 'ip': '10.0.0.1', 'subnet': '255.255.255.0'},
          {'name': 'MLS-CORE', 'type': 'multilayer_switch', 'x': 450, 'y': 220, 'ip': '10.0.1.1', 'subnet': '255.255.255.0'},
          {'name': 'SRV-DC', 'type': 'server', 'x': 200, 'y': 370, 'ip': '10.0.10.10', 'subnet': '255.255.255.0', 'gateway': '10.0.10.1', 'vlan': 10},
          {'name': 'AP-GEDUNG-A', 'type': 'access_point', 'x': 450, 'y': 390, 'vlan': 20},
          {'name': 'PC-ADMIN', 'type': 'pc', 'x': 700, 'y': 370, 'ip': '10.0.30.10', 'subnet': '255.255.255.0', 'gateway': '10.0.30.1', 'vlan': 30},
        ],
        'links': [
          {'a': 'FW-EDGE', 'a_port': 'GigabitEthernet1/1', 'b': 'MLS-CORE', 'b_port': 'GigabitEthernet1/0/1'},
          {'a': 'MLS-CORE', 'a_port': 'GigabitEthernet1/0/2', 'b': 'SRV-DC', 'b_port': 'FastEthernet0'},
          {'a': 'MLS-CORE', 'a_port': 'GigabitEthernet1/0/3', 'b': 'AP-GEDUNG-A', 'b_port': 'Port 0'},
          {'a': 'MLS-CORE', 'a_port': 'GigabitEthernet1/0/4', 'b': 'PC-ADMIN', 'b_port': 'FastEthernet0'},
        ],
      },
    ),
  ];

  static NetworkLabLocalValidation validateSpecLocally(Map<String, dynamic> spec) {
    final errors = <String>[];
    final deviceErrors = <String, List<String>>{};
    final linkErrors = <int, List<String>>{};

    void addDevErr(String name, String msg) {
      deviceErrors.putIfAbsent(name, () => []).add(msg);
      errors.add('$name: $msg');
    }

    void addLinkErr(int idx, String msg) {
      linkErrors.putIfAbsent(idx, () => []).add(msg);
      errors.add('Link #${idx + 1}: $msg');
    }

    final rawDevices = spec['devices'];
    final devices = rawDevices is List
        ? rawDevices.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];

    final seenNames = <String>{};
    final seenIps = <String, String>{};
    for (final d in devices) {
      final name = (d['name'] ?? '').toString().trim();
      if (name.isEmpty) {
        errors.add('Ada perangkat tanpa nama.');
        continue;
      }
      if (!seenNames.add(name)) {
        addDevErr(name, 'Nama perangkat duplikat.');
      }
      final ip = (d['ip'] ?? '').toString().trim();
      if (ip.isNotEmpty) {
        if (seenIps.containsKey(ip)) {
          addDevErr(name, 'IP $ip bentrok dengan ${seenIps[ip]}.');
        } else {
          seenIps[ip] = name;
        }
      }
    }

    final rawLinks = spec['links'];
    final links = rawLinks is List
        ? rawLinks.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];
    final usedPorts = <String, int>{};

    for (var i = 0; i < links.length; i++) {
      final l = links[i];
      final a = (l['a'] ?? '').toString().trim();
      final b = (l['b'] ?? '').toString().trim();
      final aPort = (l['a_port'] ?? '').toString().trim();
      final bPort = (l['b_port'] ?? '').toString().trim();

      if (a.isEmpty || !seenNames.contains(a)) {
        addLinkErr(i, 'Perangkat asal "$a" tidak ditemukan.');
      }
      if (b.isEmpty || !seenNames.contains(b)) {
        addLinkErr(i, 'Perangkat tujuan "$b" tidak ditemukan.');
      }
      if (a.isNotEmpty && a == b) {
        addLinkErr(i, 'Link tidak boleh menghubungkan perangkat ke dirinya sendiri.');
      }
      if (aPort.isEmpty || bPort.isEmpty) {
        addLinkErr(i, 'Port asal dan port tujuan wajib diisi.');
      }
      if (a.isNotEmpty && aPort.isNotEmpty) {
        final key = '$a::$aPort';
        if (usedPorts.containsKey(key)) {
          addLinkErr(i, 'Port $a:$aPort sudah dipakai di Link #${usedPorts[key]! + 1}.');
          addDevErr(a, 'Port $aPort bentrok.');
        } else {
          usedPorts[key] = i;
        }
      }
      if (b.isNotEmpty && bPort.isNotEmpty) {
        final key = '$b::$bPort';
        if (usedPorts.containsKey(key)) {
          addLinkErr(i, 'Port $b:$bPort sudah dipakai di Link #${usedPorts[key]! + 1}.');
          addDevErr(b, 'Port $bPort bentrok.');
        } else {
          usedPorts[key] = i;
        }
      }
    }

    return (errors: errors, deviceErrors: deviceErrors, linkErrors: linkErrors);
  }
}
