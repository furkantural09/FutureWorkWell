import 'package:cloud_firestore/cloud_firestore.dart';

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Future<void> saveUser({
    required String userId,
    required String name,
    required int age,
    required int weight,
    required int dailyHours,
  }) async {
    await _db.collection('users').doc(userId).set({
      'name': name,
      'age': age,
      'weight': weight,
      'dailyHours': dailyHours,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> saveExercise({
    required String userId,
    required String exerciseType,
    required int durationSeconds,
  }) async {
    await _db.collection('exercises').add({
      'userId': userId,
      'exerciseType': exerciseType,
      'durationSeconds': durationSeconds,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }
}