import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

class StatsScreen extends StatelessWidget {
  final String userId;

  const StatsScreen({super.key, required this.userId});

  String healthComment(int todayCount) {
    if (todayCount == 0) return "Bugün henüz egzersiz yapmadın.\nBoyun sağlığın için harekete geç.";
    if (todayCount == 1) return "İyi başlangıç.\nBir tekrar daha eklemek faydalı olur.";
    return "Harika gidiyorsun!\nBoyun sağlığın için çok iyi.";
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text("İstatistikler")),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('exercises')
            .where('userId', isEqualTo: userId)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text("Hata:\n${snapshot.error}"));
          }

          final docs = snapshot.data?.docs ?? [];
          if (docs.isEmpty) {
            return const Center(child: Text("Henüz egzersiz kaydın yok."));
          }

          final now = DateTime.now();
          final todayCount = _countToday(docs, now);
          final weeklyCounts = _weeklyCounts(docs, now);
          final monthlyCounts = _monthlyCounts(docs, now);
          final weeklyTotal = weeklyCounts.fold<int>(0, (p, e) => p + e.count);
          final monthlyTotal = monthlyCounts.fold<int>(0, (p, e) => p + e.count);

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                color: scheme.primary.withOpacity(0.1),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    healthComment(todayCount),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _SummaryRow(
                today: todayCount,
                week: weeklyTotal,
                month: monthlyTotal,
                color: scheme.primary,
              ),
              const SizedBox(height: 16),
              _ChartCard(
                title: "Haftalık egzersiz sayısı",
                subtitle: "Son 7 gün",
                bars: weeklyCounts
                    .asMap()
                    .entries
                    .map(
                      (e) => BarChartGroupData(
                        x: e.key,
                        barRods: [
                          BarChartRodData(
                            toY: e.value.count.toDouble(),
                            width: 16,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ],
                      ),
                    )
                    .toList(),
                labels: weeklyCounts.map((e) => e.label).toList(),
                maxY: _maxY(weeklyCounts.map((e) => e.count)),
                color: scheme.primary,
              ),
              const SizedBox(height: 16),
              _ChartCard(
                title: "Aylık egzersiz sayısı",
                subtitle: "Son 6 ay",
                bars: monthlyCounts
                    .asMap()
                    .entries
                    .map(
                      (e) => BarChartGroupData(
                        x: e.key,
                        barRods: [
                          BarChartRodData(
                            toY: e.value.count.toDouble(),
                            width: 16,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ],
                      ),
                    )
                    .toList(),
                labels: monthlyCounts.map((e) => e.label).toList(),
                maxY: _maxY(monthlyCounts.map((e) => e.count)),
                color: scheme.primary,
              ),
              const SizedBox(height: 20),
              ...docs.map((d) {
                final ts = d['createdAt'];
                final dateText = ts == null ? "-" : "${(ts as Timestamp).toDate()}";
                return Card(
                  child: ListTile(
                    title: Text(d['exerciseType'] ?? "-"),
                    subtitle: Text(dateText),
                    trailing: Text("${d['durationSeconds']} sn"),
                  ),
                );
              }),
            ],
          );
        },
      ),
    );
  }

  int _countToday(List<QueryDocumentSnapshot> docs, DateTime now) {
    return docs.where((d) {
      final ts = d['createdAt'];
      if (ts == null) return false;
      final dt = (ts as Timestamp).toDate();
      return dt.year == now.year && dt.month == now.month && dt.day == now.day;
    }).length;
  }

  List<_Point> _weeklyCounts(List<QueryDocumentSnapshot> docs, DateTime now) {
    final counts = List<_Point>.generate(7, (i) {
      final day = now.subtract(Duration(days: 6 - i));
      final label = _dayLabel(day.weekday);
      return _Point(label: label, count: 0, date: day);
    });
    for (final d in docs) {
      final ts = d['createdAt'];
      if (ts == null) continue;
      final dt = (ts as Timestamp).toDate();
      final diff = now.difference(DateTime(dt.year, dt.month, dt.day)).inDays;
      if (diff >= 0 && diff <= 6) counts[6 - diff] = counts[6 - diff].increment();
    }
    return counts;
  }

  List<_Point> _monthlyCounts(List<QueryDocumentSnapshot> docs, DateTime now) {
    final months = List<_Point>.generate(6, (i) {
      final date = DateTime(now.year, now.month - (5 - i), 1);
      final label = _monthLabel(date.month);
      return _Point(label: label, count: 0, date: date);
    });
    for (final d in docs) {
      final ts = d['createdAt'];
      if (ts == null) continue;
      final dt = (ts as Timestamp).toDate();
      for (var i = 0; i < months.length; i++) {
        final m = months[i].date;
        if (dt.year == m.year && dt.month == m.month) {
          months[i] = months[i].increment();
        }
      }
    }
    return months;
  }

  double _maxY(Iterable<int> values) {
    final max = values.isEmpty ? 1 : values.reduce((a, b) => a > b ? a : b);
    return (max == 0 ? 1 : max).toDouble();
  }

  String _dayLabel(int weekday) {
    const labels = ["P", "P", "S", "Ç", "P", "C", "C"];
    return labels[(weekday - 1) % 7];
  }

  String _monthLabel(int month) {
    const labels = ["O", "Ş", "M", "N", "M", "H", "T", "A", "E", "E", "K", "A"];
    return labels[(month - 1) % 12];
  }
}

class _Point {
  final String label;
  final int count;
  final DateTime date;
  const _Point({required this.label, required this.count, required this.date});

  _Point increment() => _Point(label: label, count: count + 1, date: date);
}

class _SummaryRow extends StatelessWidget {
  final int today;
  final int week;
  final int month;
  final Color color;
  const _SummaryRow({
    required this.today,
    required this.week,
    required this.month,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: _SummaryCard(title: "Bugün", value: today, color: color)),
        const SizedBox(width: 10),
        Expanded(child: _SummaryCard(title: "Bu hafta", value: week, color: color)),
        const SizedBox(width: 10),
        Expanded(child: _SummaryCard(title: "Bu ay", value: month, color: color)),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String title;
  final int value;
  final Color color;
  const _SummaryCard({
    required this.title,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: Column(
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(
              "$value",
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<BarChartGroupData> bars;
  final List<String> labels;
  final double maxY;
  final Color color;

  const _ChartCard({
    required this.title,
    required this.subtitle,
    required this.bars,
    required this.labels,
    required this.maxY,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(subtitle, style: TextStyle(color: Colors.grey.shade600)),
            const SizedBox(height: 12),
            SizedBox(
              height: 220,
              child: BarChart(
                BarChartData(
                  maxY: maxY,
                  barTouchData: BarTouchData(enabled: true),
                  gridData: FlGridData(show: true, drawHorizontalLine: true, horizontalInterval: 1),
                  titlesData: FlTitlesData(
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(showTitles: true, reservedSize: 30),
                    ),
                    rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (value, meta) {
                          final idx = value.toInt();
                          if (idx < 0 || idx >= labels.length) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              labels[idx],
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  barGroups: bars
                      .map(
                        (g) => g.copyWith(
                          barRods: g.barRods
                              .map(
                                (r) => r.copyWith(
                                  color: color,
                                  borderSide: BorderSide(color: color.withOpacity(0.9), width: 1),
                                ),
                              )
                              .toList(),
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
