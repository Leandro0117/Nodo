/// Los datos del formulario de registro, ya validados y recortados, tal como
/// se envían al backend.
class RegistrationForm {
  const RegistrationForm({
    required this.firstName,
    required this.lastName,
    required this.secondLastName,
    required this.dni,
    required this.email,
    required this.phone,
    required this.birthDate,
    required this.password,
    required this.isWorker,
    required this.location,
    required this.description,
    required this.categoryIds,
    required this.acceptedTerms,
  });

  final String firstName;
  final String lastName;
  final String secondLastName;
  final String dni;
  final String email;

  /// 10 dígitos, sin el +57.
  final String phone;

  /// "dd/MM/yyyy".
  final String birthDate;
  final String password;
  final bool isWorker;
  final String location;
  final String description;
  final List<String> categoryIds;
  final bool acceptedTerms;

  Map<String, dynamic> toJson() => {
        "dni": dni,
        "firstName": firstName,
        "lastName": lastName,
        "secondLastName": secondLastName,
        "email": email,
        "phone": phone,
        "birthDate": birthDate,
        "password": password,
        "isWorker": isWorker,
        "location": isWorker && location.isNotEmpty ? location : null,
        "description": isWorker && description.isNotEmpty ? description : null,
        // Los rubros van con la cuenta: el backend crea usuario, trabajador y
        // rubros juntos, o nada.
        "generalCategoryIds":
            isWorker ? categoryIds.map(int.parse).toList() : <int>[],
        "termsAccepted": acceptedTerms,
      };
}
