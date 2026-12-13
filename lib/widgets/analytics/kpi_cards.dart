import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/workout_log.dart';
import '../../providers/tracker_provider.dart';
import '../glass_card.dart';

class KPICards extends StatelessWidget {
  final List<WorkoutLog> history;
  final Color accentColor;

  const KPICards({
    super.key,
    required this.history,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    if (history.isEmpty) return const SizedBox.shrink();

    final streak = context.select<TrackerProvider, int>(
      (p) => p.state?.streak.consecutiveWeeks ?? 0,
    );

    // Calculate Favorite Muscle
    String favMuscle = _calculateFavoriteMuscle(history);

    // Calculate Total Time
    int totalSeconds = _calculateTotalTime(history);
    String timeStr = _formatTime(totalSeconds);

    return Row(
      children: [
        Expanded(
          child: _buildKPICard(
            "Ofensiva",
            "$streak ${streak == 1 ? 'Sem.' : 'Sem.'}",
            Icons.local_fire_department,
            Colors.orangeAccent,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildKPICard(
            "Músculo",
            favMuscle,
            Icons.fitness_center,
            accentColor,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildKPICard(
            "Tempo",
            timeStr,
            Icons.timer,
            Colors.blueAccent,
          ),
        ),
      ],
    );
  }

  String _calculateFavoriteMuscle(List<WorkoutLog> logs) {
    if (logs.isEmpty) return "-";
    Map<String, int> counts = {};
    for (var log in logs) {
      for (var ex in log.exercises) {
        counts[ex.muscle] = (counts[ex.muscle] ?? 0) + 1;
      }
    }
    if (counts.isEmpty) return "-";
    var sorted = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return sorted.first.key;
  }

  int _calculateTotalTime(List<WorkoutLog> logs) {
    int total = 0;
    for (var log in logs) {
      total += log.duration;
    }
    return total;
  }

  String _formatTime(int seconds) {
    if (seconds < 3600) {
      int mins = seconds ~/ 60;
      return "${mins}m";
    } else {
      double hours = seconds / 3600.0;
      return "${hours.toStringAsFixed(1)}h";
    }
  }

  Widget _buildKPICard(String title, String value, IconData icon, Color color) {
    return Builder(
      builder: (context) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return GlassCard(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          child: Column(
            children: [
              Icon(icon, color: color, size: 24),
              const SizedBox(height: 8),
              Text(
                title,
                style: TextStyle(
                  color: isDark ? Colors.white54 : const Color(0xFF6E6E73),
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: TextStyle(
                    color: isDark ? Colors.white : const Color(0xFF1C1C1E),
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
