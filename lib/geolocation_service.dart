import 'package:geolocator/geolocator.dart';

class GeolocationService {
  Future<Position?> getCurrentPosition() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        print('❌ Location services are disabled');
        return null;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          print('❌ Location permissions are denied');
          return null;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        print('❌ Location permissions are permanently denied');
        return null;
      }

      print('🔍 Récupération de la position GPS...');

      Position? lastPosition = await Geolocator.getLastKnownPosition();
      if (lastPosition != null) {
        print('✅ Position from cache: ${lastPosition.latitude}, ${lastPosition.longitude}');
        return lastPosition;
      }

      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.low,
        timeLimit: const Duration(seconds: 15),
        forceAndroidLocationManager: true,
      );
    } catch (e) {
      print('Geolocation error: $e');
      return null;
    }
  }
}