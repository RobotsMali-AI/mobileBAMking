import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'database_service.dart';

class AuthService {
  AuthService({FirebaseAuth? auth, DatabaseService? database})
    : _auth = auth ?? FirebaseAuth.instance,
      _database = database ?? DatabaseService();

  final FirebaseAuth _auth;
  final DatabaseService _database;

  Stream<User?> get user => _auth.authStateChanges();

  Future<String?> signUp(String email, String password, String fullName) async {
    try {
      await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      await _database.createUserProfile(email, fullName);
      debugPrint('[AUTH] signup succeeded email=$email');
      return null;
    } on FirebaseAuthException catch (error, stackTrace) {
      debugPrint('[AUTH] signup failed code=${error.code}: ${error.message}');
      debugPrintStack(stackTrace: stackTrace);
      return error.message ?? 'An unknown error occurred during signup.';
    } catch (error, stackTrace) {
      debugPrint('[AUTH] signup failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return error.toString();
    }
  }

  Future<String?> signIn(String email, String password) async {
    try {
      await _auth.signInWithEmailAndPassword(email: email, password: password);
      debugPrint('[AUTH] signin succeeded email=$email');
      return null;
    } on FirebaseAuthException catch (error, stackTrace) {
      debugPrint('[AUTH] signin failed code=${error.code}: ${error.message}');
      debugPrintStack(stackTrace: stackTrace);
      return error.message ?? 'An unknown error occurred during login.';
    } catch (error, stackTrace) {
      debugPrint('[AUTH] signin failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return error.toString();
    }
  }

  Future<void> signOut() async {
    await _auth.signOut();
    debugPrint('[AUTH] signed out');
  }
}
