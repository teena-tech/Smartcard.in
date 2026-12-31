import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartcard_flutter/core/services/location_helper.dart';
import 'package:smartcard_flutter/features/profile_screen/data/models/user_model.dart';

class ProfileLocalDataSource {
  static const String _userPrefix = 'user_profile_';

  static Future<void> init() async {
    // No-op for SharedPreferences initialization
  }

  Future<UserModel?> getUser(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString('$_userPrefix$userId');
    if (jsonString == null || jsonString.isEmpty) return null;
    try {
      final userJson = jsonDecode(jsonString) as Map<String, dynamic>;
      return UserModel.fromJson(userJson);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveUser(UserModel user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_userPrefix${user.id}', jsonEncode(user.toJson()));
  }

  static String _businessLocationKey(String userId, {int? workProfileId}) {
    final wp = (workProfileId != null && workProfileId > 0) ? workProfileId : 0;
    return 'business_location_${userId}_$wp';
  }

  static String _businessLocationClearedKey(String userId, {int? workProfileId}) {
    final wp = (workProfileId != null && workProfileId > 0) ? workProfileId : 0;
    return 'business_location_cleared_${userId}_$wp';
  }

  Future<void> saveBusinessLocation(
    String userId,
    BusinessLocationData location, {
    int? workProfileId,
  }) async {
    if (userId.trim().isEmpty) return;
    final uid = userId.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_businessLocationClearedKey(uid, workProfileId: workProfileId));
    await prefs.setString(
      _businessLocationKey(uid, workProfileId: workProfileId),
      jsonEncode(location.toJson()),
    );
  }

  Future<void> clearBusinessLocation(
    String userId, {
    int? workProfileId,
  }) async {
    if (userId.trim().isEmpty) return;
    final uid = userId.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(
      _businessLocationClearedKey(uid, workProfileId: workProfileId),
      true,
    );
    await prefs.remove(
      _businessLocationKey(uid, workProfileId: workProfileId),
    );
  }

  Future<bool> isBusinessLocationCleared(
    String userId, {
    int? workProfileId,
  }) async {
    if (userId.trim().isEmpty) return false;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(
          _businessLocationClearedKey(userId.trim(), workProfileId: workProfileId),
        ) ??
        false;
  }

  Future<BusinessLocationData?> getBusinessLocation(
    String userId, {
    int? workProfileId,
  }) async {
    if (userId.trim().isEmpty) return null;
    final uid = userId.trim();
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_businessLocationClearedKey(uid, workProfileId: workProfileId)) == true) {
      return null;
    }
    final key = _businessLocationKey(uid, workProfileId: workProfileId);
    final raw = prefs.getString(key) ??
        (workProfileId != null && workProfileId > 0
            ? (prefs.getBool(_businessLocationClearedKey(uid)) == true
                ? null
                : prefs.getString(_businessLocationKey(uid)))
            : null);
    if (raw == null || raw.isEmpty) return null;
    try {
      return BusinessLocationData.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }
}
