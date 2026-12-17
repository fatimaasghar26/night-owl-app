import 'package:firebase_auth/firebase_auth.dart';

import '../utils/constants.dart';
import 'db.dart';
import 'user_service.dart';

/// Registration, login and identity verification (university email or phone OTP).
class AuthService {
  AuthService._();
  static final instance = AuthService._();

  /// Set by demo mode to a mock FirebaseAuth.
  static FirebaseAuth? override;

  FirebaseAuth get _auth => override ?? FirebaseAuth.instance;

  /// Emits on sign-in/out and on profile changes such as email verification.
  Stream<User?> get userChanges => _auth.userChanges();

  User? get currentUser => _auth.currentUser;

  /// A user may use the app only after verifying their email or phone number.
  static bool isVerified(User user) =>
      user.emailVerified || (user.phoneNumber?.isNotEmpty ?? false);

  static bool isUniversityEmail(String email) {
    final e = email.trim().toLowerCase();
    return AppConfig.universityEmailSuffixes.any(e.endsWith);
  }

  Future<void> registerWithEmail({
    required String name,
    required String email,
    required String password,
  }) async {
    if (AppConfig.requireUniversityEmail && !isUniversityEmail(email)) {
      throw const AuthFailure(
          'Please register with your university email (ending in .edu.pk) '
          'or use phone verification instead.');
    }
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
          email: email.trim(), password: password);
      final user = cred.user!;
      await user.updateDisplayName(name.trim());
      await UserService.instance.ensureProfile(user, name: name.trim());
      await user.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_message(e));
    }
  }

  Future<void> signInWithEmail(String email, String password) async {
    try {
      await _auth.signInWithEmailAndPassword(email: email.trim(), password: password);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_message(e));
    }
  }

  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_message(e));
    }
  }

  Future<void> resendVerificationEmail() async => _auth.currentUser?.sendEmailVerification();

  /// Reloads the user so a freshly clicked verification link is picked up.
  Future<bool> refreshEmailVerified() async {
    await _auth.currentUser?.reload();
    return _auth.currentUser?.emailVerified ?? false;
  }

  /// Starts phone verification. On Android the code may be auto-retrieved,
  /// in which case [onAutoVerified] fires and the user is signed in directly.
  Future<void> verifyPhone({
    required String phone,
    required void Function(String verificationId, int? resendToken) onCodeSent,
    required void Function(String message) onError,
    required void Function() onAutoVerified,
    int? resendToken,
  }) async {
    await _auth.verifyPhoneNumber(
      phoneNumber: normalizePhone(phone),
      forceResendingToken: resendToken,
      timeout: const Duration(seconds: 60),
      verificationCompleted: (credential) async {
        await _auth.signInWithCredential(credential);
        onAutoVerified();
      },
      verificationFailed: (e) => onError(_message(e)),
      codeSent: onCodeSent,
      codeAutoRetrievalTimeout: (_) {},
    );
  }

  Future<void> confirmOtp(String verificationId, String code) async {
    try {
      final credential =
          PhoneAuthProvider.credential(verificationId: verificationId, smsCode: code.trim());
      await _auth.signInWithCredential(credential);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_message(e));
    }
  }

  Future<void> signOut() => _auth.signOut();

  String _message(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'That email address is not valid.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Incorrect email or password.';
      case 'email-already-in-use':
        return 'An account already exists with this email.';
      case 'weak-password':
        return 'Password should be at least 6 characters.';
      case 'invalid-phone-number':
        return 'That phone number is not valid. Use the format 03XX XXXXXXX.';
      case 'invalid-verification-code':
        return 'The code you entered is incorrect.';
      case 'session-expired':
        return 'The code has expired. Please request a new one.';
      case 'too-many-requests':
        return 'Too many attempts. Please try again later.';
      case 'network-request-failed':
        return 'No internet connection.';
      default:
        return e.message ?? 'Authentication failed (${e.code}).';
    }
  }
}

class AuthFailure implements Exception {
  final String message;
  const AuthFailure(this.message);
  @override
  String toString() => message;
}
