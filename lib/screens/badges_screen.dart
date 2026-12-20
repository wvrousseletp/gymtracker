import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/tracker_provider.dart';
import '../models/badge.dart';
import '../services/badges_service.dart';
import '../widgets/glass_card.dart';
import '../widgets/weekly_report_section.dart';

class BadgesScreen extends StatelessWidget {
  final Color accentColor;
  const BadgesScreen({super.key, required this.accentColor});

  @override
  Widget build(BuildContext context) {
    final state = Provider.of<TrackerProvider>(context).state;
    if (state == null) {
      return Scaffold(
        backgroundColor: const Color(0xFF121212),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: Icon(Icons.arrow_back_ios_new_rounded, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)), size: 20),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final unlockedIds = state.unlockedBadgeIds;
    final unlocked = BadgesService.getUnlockedBadges(unlockedIds);
    final locked = BadgesService.getLockedBadges(unlockedIds);
    final streak = state.streak;
    final currentYear = streak.currentYear;
    final bestThisYear = streak.bestStreakThisYear > streak.consecutiveWeeks
        ? streak.bestStreakThisYear
        : streak.consecutiveWeeks;
    final nextTrophy = BadgesService.nextTrophyForStreak(bestThisYear);
    final pastYears = streak.yearlyBestStreaks.entries
        .where((e) => e.key < currentYear && e.value > 0)
        .toList()
      ..sort((a, b) => b.key.compareTo(a.key));

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF121212) : const Color(0xFFF2F2F7);
    final textPrimary = isDark ? Colors.white : const Color(0xFF1C1C1E);
    final textMuted = isDark ? Colors.white70 : const Color(0xFF6E6E73);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        title: const Text("Semana & Conquistas"),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: textPrimary,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: textPrimary, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            WeeklyReportSection(
              state: state,
              accentColor: accentColor,
            ),
            const SizedBox(height: 28),
            Text(
              "Conquistas",
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: textPrimary,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 12),

            // Progress Header
            GlassCard(
              useBlur: true,
              borderRadius: 24,
              borderColor: (isDark ? Colors.white : Colors.black).withOpacity(0.06),
              padding: const EdgeInsets.all(24),
              child: Row(
                children: [
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 80,
                        height: 80,
                        child: CircularProgressIndicator(
                          value: unlocked.length / BadgesService.allBadges.length,
                          strokeWidth: 8,
                          backgroundColor: (isDark ? Colors.white : Colors.black).withOpacity(0.1),
                          color: accentColor,
                          strokeCap: StrokeCap.round,
                        ),
                      ),
                      Text(
                        "${unlocked.length}/${BadgesService.allBadges.length}",
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: textPrimary,
                        ),
                      )
                    ],
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Seu Progresso",
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          "Continue treinando para desbloquear todas as medalhas!",
                          style: TextStyle(
                            fontSize: 14,
                            color: textMuted,
                          ),
                        ),
                      ],
                    ),
                  )
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Annual Streak Trophies Section
            Text(
              "Troféus de Streak • Temporada $currentYear",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            GlassCard(
              useBlur: true,
              borderRadius: 20,
              borderColor: accentColor.withOpacity(0.25),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text("🔥", style: TextStyle(fontSize: 20)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Streak atual: ${streak.consecutiveWeeks} sem.  •  Recorde $currentYear: $bestThisYear sem.",
                              style: TextStyle(
                                color: textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              nextTrophy != null
                                  ? "Próximo troféu: ${nextTrophy.name} ($bestThisYear/${nextTrophy.weeks} semanas)"
                                  : "Todos os troféus de $currentYear conquistados!",
                              style: TextStyle(
                                color: accentColor,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (nextTrophy != null) ...[
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: (bestThisYear / nextTrophy.weeks).clamp(0.0, 1.0),
                        minHeight: 7,
                        backgroundColor: (isDark ? Colors.white : Colors.black).withOpacity(0.08),
                        valueColor: AlwaysStoppedAnimation<Color>(accentColor),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                      childAspectRatio: 0.92,
                    ),
                    itemCount: BadgesService.annualStreakTrophies.length,
                    itemBuilder: (context, idx) {
                      final trophy = BadgesService.annualStreakTrophies[idx];
                      final isUnlocked = bestThisYear >= trophy.weeks;
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                        decoration: BoxDecoration(
                          color: isUnlocked
                              ? accentColor.withOpacity(isDark ? 0.16 : 0.12)
                              : (isDark ? Colors.white : Colors.black).withOpacity(0.04),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isUnlocked
                                ? accentColor.withOpacity(0.55)
                                : (isDark ? Colors.white : Colors.black).withOpacity(0.08),
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Opacity(
                              opacity: isUnlocked ? 1.0 : 0.35,
                              child: Text(trophy.icon, style: const TextStyle(fontSize: 24)),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              trophy.name,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isUnlocked ? textPrimary : textMuted,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                height: 1.15,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              isUnlocked
                                  ? "${trophy.weeks} sem. ✓"
                                  : "$bestThisYear/${trophy.weeks} sem.",
                              style: TextStyle(
                                color: isUnlocked ? accentColor : textMuted,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  if (pastYears.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      "TEMPORADAS ANTERIORES",
                      style: TextStyle(
                        color: textMuted,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: pastYears.map((entry) {
                        final highest = BadgesService.highestTrophyForStreak(entry.value);
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: (isDark ? Colors.white : Colors.black).withOpacity(0.05),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: (isDark ? Colors.white : Colors.black).withOpacity(0.08),
                            ),
                          ),
                          child: Text(
                            "${highest?.icon ?? '🔥'} ${entry.key}: ${entry.value} sem.${highest != null ? ' (${highest.name})' : ''}",
                            style: TextStyle(
                              color: textPrimary,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 28),

            // Unlocked Badges
            if (unlocked.isNotEmpty) ...[
              Text(
                "Desbloqueadas",
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                ),
              ),
              const SizedBox(height: 16),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  childAspectRatio: 0.8,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                itemCount: unlocked.length,
                itemBuilder: (context, index) {
                  final badge = unlocked[index];
                  return _BadgeItem(badge: badge, isLocked: false, accentColor: accentColor);
                },
              ),
              const SizedBox(height: 32),
            ],

            // Locked Badges
            if (locked.isNotEmpty) ...[
              Text(
                "Ainda Bloqueadas",
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF1C1C1E)),
                ),
              ),
              const SizedBox(height: 16),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  childAspectRatio: 0.8,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                itemCount: locked.length,
                itemBuilder: (context, index) {
                  final badge = locked[index];
                  return _BadgeItem(badge: badge, isLocked: true, accentColor: accentColor);
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BadgeItem extends StatelessWidget {
  final AppBadge badge;
  final bool isLocked;
  final Color accentColor;

  const _BadgeItem({
    required this.badge,
    required this.isLocked,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isLocked ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.02) : accentColor.withOpacity(0.15);
    final borderColor = isLocked ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.05) : accentColor.withOpacity(0.3);

    return GestureDetector(
      onTap: () {
        // Show details dialog
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: const Color(0xFF1E1E1E),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 16),
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: bgColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: borderColor, width: 2),
                  ),
                  child: Center(
                    child: Text(
                      badge.icon,
                      style: TextStyle(
                        fontSize: 40,
                        color: isLocked ? (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : const Color(0xFFC7C7CC)) : Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  badge.name,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: isLocked ? (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)) : Colors.white,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  badge.description,
                  style: TextStyle(
                    fontSize: 14,
                    color: (Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF3C3C43)),
                    height: 1.4,
                  ),
                  textAlign: TextAlign.center,
                ),
                if (isLocked) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black26,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.lock, size: 14, color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73))),
                        const SizedBox(width: 6),
                        Text("Bloqueada", style: TextStyle(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)), fontSize: 12)),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white.withOpacity(0.1),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: Colors.white.withOpacity(0.12)),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: const Text("Fechar", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  ),
                ),
              ],
            ),
          ),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: borderColor),
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isLocked ? (Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black).withOpacity(0.05) : accentColor.withOpacity(0.2),
                shape: BoxShape.circle,
              ),
              child: Text(
                badge.icon,
                style: TextStyle(
                  fontSize: 28,
                  color: isLocked ? (Theme.of(context).brightness == Brightness.dark ? Colors.white24 : const Color(0xFFC7C7CC)) : Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              badge.name,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isLocked ? (Theme.of(context).brightness == Brightness.dark ? Colors.white54 : const Color(0xFF6E6E73)) : Colors.white,
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
