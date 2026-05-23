import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import '../services/firestore_service.dart';

class ExerciseScreen extends StatefulWidget {
  final String userId;
  final String exerciseType;

  const ExerciseScreen({
    super.key,
    required this.userId,
    required this.exerciseType,
  });

  @override
  State<ExerciseScreen> createState() => _ExerciseScreenState();
}

class _ExerciseScreenState extends State<ExerciseScreen>
    with SingleTickerProviderStateMixin {
  late List<_ExerciseStep> steps;
  late int stepDurationSeconds;

  int currentStep = 0;
  late int secondsLeft;
  bool started = false;
  Timer? timer;

  CameraController? _cameraController;
  bool _isCameraInitialized = false;
  bool _isCorrectPose = false;
  int _consecutiveCorrectFrames = 0;
  bool _isBusy = false;

  final PoseDetector _poseDetector = PoseDetector(options: PoseDetectorOptions());

  late AnimationController _controller;
  late Animation<double> _rotation;

  @override
  void initState() {
    super.initState();
    _initExerciseData();
    secondsLeft = stepDurationSeconds;
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _setRotation();
    _initializeCamera();
  }

  Future<void> _initializeCamera() async {
    final cameras = await availableCameras();
    if (cameras.isEmpty) return;

    _cameraController = CameraController(
      cameras.firstWhere(
        (cam) => cam.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      ),
      ResolutionPreset.medium,
      enableAudio: false,
    );

    try {
      await _cameraController!.initialize();
      if (mounted) {
        setState(() {
          _isCameraInitialized = true;
        });
        _cameraController!.startImageStream(_processCameraImage);
      }
    } catch (e) {
      debugPrint("Kamera hatası: $e");
    }
  }

  Future<void> _processCameraImage(CameraImage image) async {
    if (_isBusy || !started || isFinished) return;
    _isBusy = true;

    try {
      final inputImage = _inputImageFromCameraImage(image);
      if (inputImage == null) return;

      final poses = await _poseDetector.processImage(inputImage);
      
      if (poses.isNotEmpty) {
        _checkPose(poses.first);
      } else {
        // Kullanıcı kadrajdan çıkarsa veya vücut algılanmazsa duruşu yanlış say
        if (mounted && _isCorrectPose) {
          setState(() => _isCorrectPose = false);
        }
      }
    } catch (e) {
      debugPrint("İşleme hatası: $e");
    } finally {
      _isBusy = false;
    }
  }

  void _checkPose(Pose pose) {
    if (widget.exerciseType != 'Boyun Egzersizi') {
      setState(() => _isCorrectPose = true); // Diğerleri için şimdilik varsayılan true
      return;
    }

    final nose = pose.landmarks[PoseLandmarkType.nose];
    final leftShoulder = pose.landmarks[PoseLandmarkType.leftShoulder];
    final rightShoulder = pose.landmarks[PoseLandmarkType.rightShoulder];

    if (nose == null || leftShoulder == null || rightShoulder == null) return;

    // Omuzların orta noktasını bul
    final shoulderCenterX = (leftShoulder.x + rightShoulder.x) / 2;
    final shoulderWidth = (leftShoulder.x - rightShoulder.x).abs();
    final shoulderLineY = (leftShoulder.y + rightShoulder.y) / 2;
    final stepTitle = steps[currentStep].title;
    
    // Hassasiyetleri daha kullanıcı dostu seviyelere çekiyoruz
    final horizontalThreshold = shoulderWidth * 0.15; // %18 -> %15 (Daha kolay sağ/sol)
    final verticalThreshold = shoulderWidth * 0.32;   // %10 -> %32 (Öne eğilmeyi çok daha kolay algılar)

    bool isCorrect = false;

    if (stepTitle == 'Sağ yana eğ') {
      isCorrect = nose.x < (shoulderCenterX - horizontalThreshold);
    } else if (stepTitle == 'Sola eğ') {
      isCorrect = nose.x > (shoulderCenterX + horizontalThreshold);
    } else if (stepTitle == 'Öne eğ') {
      // Burun ile omuz çizgisi arasındaki dikey mesafe azaldığında algılar.
      isCorrect = nose.y > (shoulderLineY - verticalThreshold);
    } else if (stepTitle == 'Tamamlandı' || stepTitle == 'Dinlen') {
      isCorrect = true;
    }

    // Titremeyi önlemek için ardışık kare kontrolü
    if (isCorrect) {
      _consecutiveCorrectFrames++;
    } else {
      _consecutiveCorrectFrames = 0;
    }

    // Eğer hareket 2-3 kare boyunca tutarlıysa durumu güncelle
    bool stableResult = _consecutiveCorrectFrames >= 2;
    if (mounted && _isCorrectPose != stableResult) {
      setState(() => _isCorrectPose = stableResult);
    }
  }

  InputImage? _inputImageFromCameraImage(CameraImage image) {
    final sensorOrientation = _cameraController!.description.sensorOrientation;
    InputImageRotation? rotation;
    if (Platform.isAndroid) {
      var rotations = {
        0: InputImageRotation.rotation0deg,
        90: InputImageRotation.rotation90deg,
        180: InputImageRotation.rotation180deg,
        270: InputImageRotation.rotation270deg,
      };
      rotation = rotations[sensorOrientation];
    }
    if (rotation == null) return null;

    // Android'de YUV_420_888 formatındaki tüm katmanları birleştiriyoruz
    final WriteBuffer allBytes = WriteBuffer();
    for (final Plane plane in image.planes) {
      allBytes.putUint8List(plane.bytes);
    }
    final bytes = allBytes.done().buffer.asUint8List();

    return InputImage.fromBytes(
      bytes: bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        // Android için NV21 en stabil formattır
        format: InputImageFormat.nv21,
        bytesPerRow: image.planes[0].bytesPerRow,
      ),
    );
  }

  void _initExerciseData() {
    if (widget.exerciseType == 'Göz Egzersizi') {
      stepDurationSeconds = 4;
      steps = const [
        _ExerciseStep(title: 'Yukarı Bak', description: 'Başını oynatmadan yukarı bak.', angle: -0.15),
        _ExerciseStep(title: 'Aşağı Bak', description: 'Gözlerinle aşağı bak.', angle: 0.15),
        _ExerciseStep(title: 'Sola Bak', description: 'Başın sabit, sola bak.', angle: -0.3),
        _ExerciseStep(title: 'Sağa Bak', description: 'Şimdi sağa bak.', angle: 0.3),
        _ExerciseStep(title: 'Dinlen', description: 'Gözlerini kapat ve bekle.', angle: 0.0),
        _ExerciseStep(title: 'Tamamlandı', description: 'Göz egzersizi bitti.', angle: 0.0),
      ];
    } else if (widget.exerciseType == 'Nefes Egzersizi') {
      stepDurationSeconds = 5;
      steps = const [
        _ExerciseStep(title: 'Nefes Al', description: 'Burnundan derin nefes al.', angle: 0.1),
        _ExerciseStep(title: 'Tut', description: 'Nefesini tut.', angle: 0.0),
        _ExerciseStep(title: 'Ver', description: 'Ağzından yavaşça ver.', angle: -0.1),
        _ExerciseStep(title: 'Nefes Al', description: 'Tekrar derin nefes al.', angle: 0.1),
        _ExerciseStep(title: 'Tut', description: 'Tut.', angle: 0.0),
        _ExerciseStep(title: 'Ver', description: 'Ver.', angle: -0.1),
        _ExerciseStep(title: 'Tamamlandı', description: 'Nefes egzersizi bitti.', angle: 0.0),
      ];
    } else {
      stepDurationSeconds = 10;
      steps = const [
        _ExerciseStep(title: 'Sağ yana eğ', description: 'Başını yavaşça sağa doğru eğ.', angle: 0.45),
        _ExerciseStep(title: 'Sola eğ', description: 'Başını yavaşça sola doğru eğ.', angle: -0.45),
        _ExerciseStep(title: 'Öne eğ', description: 'Başını öne doğru getir.', angle: 0.25),
        _ExerciseStep(title: 'Tamamlandı', description: 'Boyun egzersizi bitti.', angle: 0.0),
      ];
    }
  }

  void _setRotation() {
    final angle = steps[currentStep].angle;
    _rotation = Tween(begin: 0.0, end: angle).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
    _controller.forward(from: 0);
  }

  void startExercise() {
    timer?.cancel();
    setState(() {
      started = true;
      currentStep = 0;
      _isCorrectPose = false;
      _consecutiveCorrectFrames = 0;
      secondsLeft = stepDurationSeconds;
    });
    _setRotation();
    _startTimer();
  }

  void _startTimer() {
    timer?.cancel();
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (secondsLeft > 0) {
        // Sadece duruş doğruysa (kamera onay verdiyse) süreyi azalt
        if (_isCorrectPose) {
          setState(() => secondsLeft--);
        }
      } else {
        t.cancel();
        nextStep();
      }
    });
  }

  void nextStep() {
    timer?.cancel();
    final isLastTimedStep = currentStep < steps.length - 2;

    if (isLastTimedStep) {
      setState(() {
        currentStep++;
        _isCorrectPose = false;
        _consecutiveCorrectFrames = 0;
        secondsLeft = stepDurationSeconds;
      });
      _setRotation();
      _startTimer();
    } else {
      setState(() {
        currentStep = steps.length - 1;
        started = false;
      });
      _setRotation();
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    _poseDetector.close();
    _cameraController?.dispose();
    _controller.dispose();
    super.dispose();
  }

  double get progress =>
      currentStep / (steps.length - 1 == 0 ? 1 : (steps.length - 1));

  bool get isFinished => currentStep == steps.length - 1;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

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
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              children: [
                _buildHeader(),
                const SizedBox(height: 16),
                Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    _buildHeroCard(scheme),
                    if (_isCameraInitialized && started)
                      Container(
                        margin: const EdgeInsets.all(12),
                        height: 90,
                        width: 70,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _isCorrectPose ? Colors.green : Colors.red,
                            width: 2,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: CameraPreview(_cameraController!),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                if (started && !isFinished) _buildPoseFeedback(),
                if (started && !isFinished) const SizedBox(height: 16),
                _buildStepsCard(scheme),
                const SizedBox(height: 14),
                _buildProgress(scheme),
                const Spacer(),
                _buildActions(scheme),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        const SizedBox(width: 8),
        Text(
          widget.exerciseType,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _buildPoseFeedback() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
      decoration: BoxDecoration(
        color: _isCorrectPose ? Colors.green.withOpacity(0.15) : Colors.red.withOpacity(0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _isCorrectPose ? Colors.green : Colors.red, width: 1.5),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            _isCorrectPose ? Icons.check_circle : Icons.warning_amber_rounded,
            color: _isCorrectPose ? Colors.green : Colors.red,
          ),
          const SizedBox(width: 10),
          Text(
            _isCorrectPose ? "Harika! Duruş Doğru" : "Hareketi Yapın",
            style: TextStyle(
              color: _isCorrectPose ? Colors.green : Colors.red,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroCard(ColorScheme scheme) {
    return Card(
      elevation: 4,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            AnimatedBuilder(
              animation: _rotation,
              builder: (_, child) =>
                  Transform.rotate(angle: _rotation.value, child: child),
              child: Container(
                height: 86,
                width: 86,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [scheme.primary, scheme.primary.withOpacity(0.65)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: scheme.primary.withOpacity(0.3),
                      blurRadius: 14,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Icon(
                  _getIcon(),
                  size: 48,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    steps[currentStep].title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    started && !isFinished
                        ? 'Hareket sürüyor...'
                        : isFinished
                            ? 'Harika! Bitirmek için kaydet.'
                            : 'Hazır olduğunda başlat.',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (started && !isFinished)
                    _CountdownChip(secondsLeft: secondsLeft, color: scheme.primary),
                  if (!started && !isFinished)
                    _SoftChip(
                      label: '${stepDurationSeconds}s x ${steps.length - 1} hareket',
                      color: scheme.primary,
                    ),
                  if (isFinished)
                    const _SoftChip(label: 'Egzersiz tamamlandı', color: Colors.green),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _getIcon() {
    if (widget.exerciseType == 'Göz Egzersizi') return Icons.remove_red_eye_rounded;
    if (widget.exerciseType == 'Nefes Egzersizi') return Icons.air_rounded;
    return Icons.accessibility_new_rounded;
  }

  Widget _buildStepsCard(ColorScheme scheme) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: Column(
            key: ValueKey(currentStep),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Adım ${currentStep + 1}/${steps.length - 1}',
                style: TextStyle(
                  fontSize: 14,
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                steps[currentStep].title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                steps[currentStep].description,
                style: TextStyle(
                  fontSize: 15,
                  color: Colors.grey.shade700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProgress(ColorScheme scheme) {
    return Column(
      children: [
        LinearProgressIndicator(
          value: progress,
          minHeight: 10,
          borderRadius: BorderRadius.circular(20),
          color: scheme.primary,
          backgroundColor: Colors.white.withOpacity(0.35),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(
            steps.length - 1,
            (index) => _Dot(
              active: index <= currentStep,
              color: scheme.primary,
              label: (index + 1).toString(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActions(ColorScheme scheme) {
    if (isFinished) {
      return Column(
        children: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              icon: const Icon(Icons.check_circle),
              label: const Text('Bitir ve kaydet'),
              onPressed: () async {
                final service = FirestoreService();
                await service.saveExercise(
                  userId: widget.userId,
                  exerciseType: widget.exerciseType,
                  durationSeconds: stepDurationSeconds * (steps.length - 1),
                );
                if (mounted) Navigator.pop(context, true);
              },
            ),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Geri dön'),
          ),
        ],
      );
    }

    if (!started) {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Egzersizi başlat'),
          onPressed: startExercise,
        ),
      );
    }

    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: scheme.primary,
              side: BorderSide(color: scheme.primary),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () {
              timer?.cancel();
              setState(() {
                started = false;
                secondsLeft = stepDurationSeconds;
              });
            },
            child: const Text('Durdur'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ElevatedButton(
            onPressed: secondsLeft > 0 ? null : nextStep,
            child: Text(currentStep >= steps.length - 2 ? 'Bitir' : 'Sonraki'),
          ),
        ),
      ],
    );
  }
}

class _ExerciseStep {
  final String title;
  final String description;
  final double angle;
  const _ExerciseStep({
    required this.title,
    required this.description,
    required this.angle,
  });
}

class _CountdownChip extends StatelessWidget {
  final int secondsLeft;
  final Color color;
  const _CountdownChip({
    required this.secondsLeft,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.timer_rounded, color: color, size: 18),
          const SizedBox(width: 6),
          Text(
            '$secondsLeft sn',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _SoftChip extends StatelessWidget {
  final String label;
  final Color color;
  const _SoftChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final bool active;
  final Color color;
  final String label;
  const _Dot({required this.active, required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 12,
          width: 12,
          decoration: BoxDecoration(
            color: active ? color : Colors.white.withOpacity(0.4),
            shape: BoxShape.circle,
            border: Border.all(
              color: active ? color.withOpacity(0.8) : Colors.white.withOpacity(0.5),
              width: 1.4,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withOpacity(0.85),
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
