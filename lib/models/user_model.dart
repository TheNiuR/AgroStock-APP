class UserModel {
  final String rut;
  final String nombre;
  final String rol;
  final String? token;
  final bool isGuest;

  UserModel({
    required this.rut,
    required this.nombre,
    required this.rol,
    this.token,
    this.isGuest = false,
  });

  factory UserModel.guest() {
    return UserModel(
      rut: 'INVITADO',
      nombre: 'Operario Invitado',
      rol: 'Invitado',
      token: null,
      isGuest: true,
    );
  }

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      rut: json['rut'] ?? '',
      nombre: json['nombre'] ?? 'Usuario',
      rol: json['rol'] ?? 'Operario',
      token: json['token'] ?? json['access_token'],
      isGuest: json['is_guest'] ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'rut': rut,
      'nombre': nombre,
      'rol': rol,
      'token': token,
      'is_guest': isGuest,
    };
  }

  Map<String, dynamic> toMap() {
    return {
      'rut': rut,
      'nombre': nombre,
      'rol': rol,
      'token': token,
      'isGuest': isGuest ? 1 : 0,
    };
  }

  factory UserModel.fromMap(Map<String, dynamic> map) {
    return UserModel(
      rut: map['rut'] ?? '',
      nombre: map['nombre'] ?? '',
      rol: map['rol'] ?? '',
      token: map['token'],
      isGuest: (map['isGuest'] ?? 0) == 1,
    );
  }
}
