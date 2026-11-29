import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/firestore_service.dart';
import 'dashboard_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final nameController = TextEditingController();
  final ageController = TextEditingController();
  final weightController = TextEditingController();
  int hours = 6;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _tryResumeUser();
  }

  Future<void> _tryResumeUser() async {
    final prefs = await SharedPreferences.getInstance();
    final savedId = prefs.getString('userId');
    final savedName = prefs.getString('userName');
    final savedHours = prefs.getInt('dailyHours');
    final savedAge = prefs.getInt('userAge');
    final savedWeight = prefs.getInt('userWeight');

    if (savedId != null && savedName != null && savedHours != null && savedAge != null && savedWeight != null && mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => DashboardScreen(
            userId: savedId,
            userName: savedName,
            hours: savedHours,
            age: savedAge,
            weight: savedWeight,
          ),
        ),
      );
      return;
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _onStart() async {
    final name = nameController.text.trim();
    final age = int.tryParse(ageController.text) ?? 0;
    final weight = int.tryParse(weightController.text) ?? 0;
    
    if (name.isEmpty || age <= 0 || weight <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Lütfen tüm alanları eksiksiz doldurun.")),
      );
      return;
    }

    setState(() => loading = true);

    try {
      // Veritabanına yazabilmek için önce anonim giriş yapıyoruz
      if (FirebaseAuth.instance.currentUser == null) {
        await FirebaseAuth.instance.signInAnonymously();
      }
      final userId = FirebaseAuth.instance.currentUser!.uid;

    await FirestoreService().saveUser(
      userId: userId,
      name: name,
      age: age,
      weight: weight,
      dailyHours: hours,
    );

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('userId', userId);
    await prefs.setString('userName', name);
    await prefs.setInt('dailyHours', hours);
    await prefs.setInt('userAge', age);
    await prefs.setInt('userWeight', weight);

    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => DashboardScreen(
          userId: userId,
          userName: name,
          hours: hours,
          age: age,
          weight: weight,
        ),
      ),
    );
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        setState(() => loading = false);
        String msg = "Giriş hatası: ${e.message}";
        if (e.code == 'operation-not-allowed') {
          msg = "Lütfen Firebase Konsol'dan 'Authentication > Sign-in method > Anonymous' seçeneğini etkinleştirin.";
        }
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    } catch (e) {
      if (mounted) {
        setState(() => loading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Bir hata oluştu: $e")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text("Bilgiler")),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: "İsim",
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ageController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: "Yaş",
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: weightController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: "Kilo (kg)",
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                "Günde kaç saat bilgisayar başındasın?",
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            Slider(
              min: 1,
              max: 12,
              divisions: 11,
              value: hours.toDouble(),
              label: "$hours saat",
              onChanged: (v) => setState(() => hours = v.toInt()),
            ),
            const SizedBox(height: 30),
            ElevatedButton(
              onPressed: _onStart,
              child: const Text("Başla"),
            ),
          ],
        ),
      ),
    );
  }
}
