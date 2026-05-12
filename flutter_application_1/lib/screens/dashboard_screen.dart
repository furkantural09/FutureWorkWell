import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import '../services/notification_service.dart';
import 'exercise_screen.dart';
import 'stats_screen.dart';

class DashboardScreen extends StatefulWidget {
  final String userId;
  final String userName;
  final int hours;
  final int age;
  final int weight;

  const DashboardScreen({
    super.key,
    required this.userId,
    required this.userName,
    required this.hours,
    required this.age,
    required this.weight,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  static const int breakSeconds = 45 * 60;
  int remainingSeconds = breakSeconds;
  Timer? timer;
  bool _isTimerRunning = false;
  int _selectedIndex = 1; // Varsayılan olarak Egzersizler sekmesi

  final Map<int, String> dailyMotivation = const {
    DateTime.monday: "Pazartesi: Küçük bir esneme büyük fark yaratır.",
    DateTime.tuesday: "Salı: 5 dakikalık boyun egzersiziyle rahatla.",
    DateTime.wednesday: "Çarşamba: Omuzlarını gevşet, derin nefes al.",
    DateTime.thursday: "Perşembe: Dik otur, ekranı göz hizasına al.",
    DateTime.friday: "Cuma: Hafta sonuna zinde gir, şimdi hareket et.",
    DateTime.saturday: "Cumartesi: Kısa bir germe yap, enerjini koru.",
    DateTime.sunday: "Pazar: Nazikçe esne, yeni haftaya hazırlan.",
  };

  final Map<int, String> dailyPostureTips = const {
    DateTime.monday: "Monitörün üst kenarı göz hizasında olmalı.",
    DateTime.tuesday: "Ayakların yere tam basmalı, gerekirse destek kullan.",
    DateTime.wednesday: "Sırtın sandalyeye tam yaslanmalı, boşluk kalmamalı.",
    DateTime.thursday: "Klavye ve fare dirsek hizasında durmalı.",
    DateTime.friday: "Her 30 dakikada bir ayağa kalkıp dolaşmalısın.",
    DateTime.saturday: "Telefona bakarken boynunu çok fazla eğme.",
    DateTime.sunday: "Yatarak bilgisayar kullanmaktan kaçın.",
  };

  String get todayMotivation =>
      dailyMotivation[DateTime.now().weekday] ??
      "Harekete geç ve boynunu rahatlat.";
  
  String get todayPostureTip => dailyPostureTips[DateTime.now().weekday] ?? "Dik durmaya özen göster.";

  // Ses oynatıcı
  final AudioPlayer _player = AudioPlayer();
  String? _currentSound; // o anda çalan asset adı

  @override
  void initState() {
    super.initState();
    _scheduleBreakNotification();
    // Otomatik başlatma kaldırıldı, manuel kontrol eklendi.
  }

  void _toggleTimer() {
    setState(() => _isTimerRunning = !_isTimerRunning);
    if (_isTimerRunning) {
      _startTimer();
    } else {
      timer?.cancel();
    }
  }

  void _startTimer() {
    timer?.cancel();
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (remainingSeconds > 0) {
        setState(() => remainingSeconds--);
      } else {
        NotificationService.showAutoBreakNotification();
        setState(() => remainingSeconds = breakSeconds);
        _scheduleBreakNotification();
      }
    });
  }

  Future<void> _scheduleBreakNotification() async {
    await NotificationService.scheduleBreakReminder(
      intervalMinutes: breakSeconds ~/ 60,
      respectQuietHours: true,
      quietStartHour: 22,
      quietEndHour: 7,
    );
  }

  String formatTime(int s) {
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final sec = (s % 60).toString().padLeft(2, '0');
    return "$m:$sec";
  }

  Future<void> _toggleSound(String asset) async {
    if (_currentSound == asset) {
      await _player.stop();
      setState(() => _currentSound = null);
      return;
    }
    await _player.stop();
    await _player.setReleaseMode(ReleaseMode.loop);
    await _player.play(AssetSource(asset));
    setState(() => _currentSound = asset);
  }

  @override
  void dispose() {
    timer?.cancel();
    NotificationService.cancelBreakReminder();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final List<Widget> pages = [
      _buildSoundsTab(scheme),
      _buildExercisesTab(scheme, context),
      _buildProfileTab(scheme, context),
    ];

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF0F172A), Color(0xFF152238)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: pages[_selectedIndex],
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (i) => setState(() => _selectedIndex = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.music_note_rounded),
            label: 'Sesler',
          ),
          NavigationDestination(
            icon: Icon(Icons.fitness_center_rounded),
            label: 'Egzersizler',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_rounded),
            label: 'Profil',
          ),
        ],
      ),
    );
  }

  Widget _buildTimerCard(ColorScheme scheme) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Sonraki mola",
              style: TextStyle(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(Icons.timer_rounded, color: scheme.primary, size: 30),
                    const SizedBox(width: 12),
                    Text(
                      formatTime(remainingSeconds),
                      style: const TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  onPressed: _toggleTimer,
                  icon: Icon(_isTimerRunning ? Icons.pause_circle_filled : Icons.play_circle_fill),
                  iconSize: 48,
                  color: scheme.primary,
                ),
              ],
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: 1 - (remainingSeconds / breakSeconds),
              minHeight: 8,
              borderRadius: BorderRadius.circular(10),
              color: scheme.primary,
              backgroundColor: scheme.primary.withOpacity(0.15),
            ),
          ],
        ),
      ),
    );
  }

  // --- SEKMELER (TABS) ---

  Widget _buildSoundsTab(ColorScheme scheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text("Arka Plan Sesleri", style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 20),
        Expanded(child: _buildSoundGrid()),
      ],
    );
  }

  Widget _buildExercisesTab(ColorScheme scheme, BuildContext context) {
    return Column(
      children: [
        _buildTimerCard(scheme),
        const SizedBox(height: 20),
        const Align(alignment: Alignment.centerLeft, child: Text("Hızlı Egzersizler", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold))),
        const SizedBox(height: 10),
        _buildExerciseButton(context, "Boyun Egzersizi", Icons.accessibility_new_rounded),
        const SizedBox(height: 12),
        _buildExerciseButton(context, "Göz Egzersizi", Icons.remove_red_eye_rounded),
        const SizedBox(height: 12),
        _buildExerciseButton(context, "Nefes Egzersizi", Icons.air_rounded),
        const SizedBox(height: 20),
        _buildMotivationCard(),
      ],
    );
  }

  Widget _buildProfileTab(ColorScheme scheme, BuildContext context) {
    return Column(
      children: [
        _buildUserInfo(scheme),
        const SizedBox(height: 20),
        _buildStatsButton(scheme, context),
        const SizedBox(height: 20),
        _buildTipCard(),
        const SizedBox(height: 10),
        _buildSuggestionCard(),
      ],
    );
  }

  // --- YARDIMCI WIDGETLAR ---

  Widget _buildUserInfo(ColorScheme scheme) {
    return Row(
      children: [
        CircleAvatar(
          backgroundColor: scheme.primary.withOpacity(0.15),
          child: Icon(Icons.person, color: scheme.primary),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Merhaba, ${widget.userName}",
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              "Günlük hedef: ${widget.hours} saat",
              style: TextStyle(
                color: Colors.white.withOpacity(0.75),
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              "${widget.age} Yaş • ${widget.weight} Kg",
              style: TextStyle(
                color: Colors.white.withOpacity(0.75),
                fontSize: 14,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildExerciseButton(BuildContext context, String title, IconData icon) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        icon: Icon(icon),
        label: Text(title),
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ExerciseScreen(userId: widget.userId, exerciseType: title),
            ),
          );
          setState(() {
            remainingSeconds = breakSeconds;
            _isTimerRunning = false;
          });
          timer?.cancel();
          _scheduleBreakNotification();
        },
      ),
    );
  }

  Widget _buildStatsButton(ColorScheme scheme, BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: BorderSide(color: scheme.primary),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              backgroundColor: Colors.white.withOpacity(0.04),
            ),
            icon: const Icon(Icons.bar_chart_rounded),
            label: const Text("İstatistikler"),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => StatsScreen(userId: widget.userId),
                ),
              );
            },
      ),
    );
  }

  Widget _buildTipCard() {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: const [
            Icon(Icons.lightbulb_outline, color: Colors.amber),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                "Her 45 dakikada kısa bir boyun egzersizi yaparak gerginliği azaltabilirsin.",
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMotivationCard() {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Icon(Icons.emoji_emotions_outlined, color: Colors.orange),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                todayMotivation,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuggestionCard() {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Icon(Icons.chair_alt, color: Colors.teal),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                todayPostureTip,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSoundGrid() {
    final sounds = [
      ('Yağmur', 'sounds/rain.mp3', Icons.water_drop),
      ('Ateş', 'sounds/fire.mp3', Icons.local_fire_department),
      ('Dalga', 'sounds/wave.mp3', Icons.waves),
      ('Kuş', 'sounds/bird.mp3', Icons.flutter_dash),
    ];

    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.5,
      ),
      itemCount: sounds.length,
      itemBuilder: (context, index) {
        final s = sounds[index];
        final isActive = _currentSound == s.$2;
        return GestureDetector(
          onTap: () => _toggleSound(s.$2),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            decoration: BoxDecoration(
              color: isActive ? Colors.teal : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: isActive ? Colors.tealAccent : Colors.transparent, width: 2),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(s.$3, size: 32, color: isActive ? Colors.white : Colors.black54),
                const SizedBox(height: 8),
                Text(s.$1, style: TextStyle(color: isActive ? Colors.white : Colors.black87, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        );
      },
    );
  }
}