import 'package:flutter/foundation.dart';
import 'package:nodo/core/services/location_service.dart';
import 'package:nodo/models/location.dart';

class LocationProvider extends ChangeNotifier {
  final LocationService _service = LocationService();

  List<Location> _locations = [];
  bool _isLoading = false;
  bool _loaded = false;

  List<Location> get locations => _locations;
  bool get isLoading => _isLoading;

  /// Mensaje para mostrar si la última carga falló; null si cargó bien.
  String? _error;
  String? get error => _error;

  Future<void> cargarUbicaciones() async {
    if (_loaded) return;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _locations = await _service.obtenerUbicaciones();
      _loaded = true;
    } catch (e) {
      debugPrint('Error al cargar ubicaciones: $e');
      _error = 'No pudimos cargar las ubicaciones.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
