class EcuModule {
  final String name;
  final String header;
  final String cmd;

  EcuModule({required this.name, required this.header, required this.cmd});

  factory EcuModule.fromJson(Map<String, dynamic> json) {
    return EcuModule(
      name: json['name'],
      header: json['header'],
      cmd: json['cmd'],
    );
  }
}

class CarBrand {
  final String id;
  final String name;
  final List<EcuModule> modules;

  CarBrand({required this.id, required this.name, required this.modules});

  factory CarBrand.fromJson(Map<String, dynamic> json) {
    return CarBrand(
      id: json['id'],
      name: json['name'],
      modules: (json['modules'] as List)
          .map((m) => EcuModule.fromJson(m))
          .toList(),
    );
  }
}
