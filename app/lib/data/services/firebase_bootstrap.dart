import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class FirebaseBootstrapResult {
  const FirebaseBootstrapResult({required this.isAvailable, this.errorMessage});

  final bool isAvailable;
  final String? errorMessage;
}

abstract final class FirebaseBootstrapService {
  static Future<FirebaseBootstrapResult> initialize() async {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      return const FirebaseBootstrapResult(isAvailable: true);
    } on Object catch (error, stackTrace) {
      debugPrint('[FirebaseBootstrap] 초기화 건너뜀 (설정 파일 확인 필요): $error');
      debugPrintStack(stackTrace: stackTrace);
      return FirebaseBootstrapResult(
        isAvailable: false,
        errorMessage: error.toString(),
      );
    }
  }
}
