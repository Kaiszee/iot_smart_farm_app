import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme.dart';
import '../../services/weather_hold_service.dart';

class IrrigationLogScreen extends StatelessWidget {
  const IrrigationLogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemeColors.bg(context),
      appBar: AppBar(
        backgroundColor: ThemeColors.bg(context),
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: ThemeColors.textPrimary(context)),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Weather Hold Log',
          style: TextStyle(
            color: ThemeColors.textPrimary(context),
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
      body: StreamBuilder<List<HoldLogEntry>>(
        stream: WeatherHoldService().getLogsStream(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            );
          }

          final entries = snap.data ?? [];

          if (entries.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.water_drop_outlined,
                      size: 56, color: ThemeColors.textSecondary(context).withOpacity(0.3)),
                  const SizedBox(height: 14),
                  Text(
                    'No hold events yet',
                    style: TextStyle(
                      color: ThemeColors.textSecondary(context).withOpacity(0.5),
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'When auto-irrigation is paused due to rain,\nit will appear here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: ThemeColors.textSecondary(context).withOpacity(0.35),
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            );
          }

          // Stats strip
          final holdCount = entries.where((e) => e.isHold).length;
          final totalMinutes = entries
              .where((e) => !e.isHold && e.durationMinutes != null)
              .fold<int>(0, (sum, e) => sum + e.durationMinutes!);
          final totalHours = totalMinutes ~/ 60;
          final remMinutes = totalMinutes % 60;
          final totalLabel = totalMinutes == 0
              ? '0m'
              : totalHours > 0
                  ? '${totalHours}h ${remMinutes}m'
                  : '${totalMinutes}m';

          return Column(
            children: [
              // Stats strip
              Container(
                margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.primary.withOpacity(0.18)),
                ),
                child: Row(
                  children: [
                    _StatItem(
                      icon: Icons.pause_circle_outline,
                      label: 'Times paused',
                      value: '$holdCount',
                    ),
                    Container(
                      width: 1,
                      height: 36,
                      color: ThemeColors.border(context),
                      margin: const EdgeInsets.symmetric(horizontal: 16),
                    ),
                    _StatItem(
                      icon: Icons.water_drop_outlined,
                      label: 'Water saved',
                      value: totalLabel,
                      subtitle: 'irrigation time',
                    ),
                  ],
                ),
              ),

              // Log list
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  itemCount: entries.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, i) => _LogCard(entry: entries[i]),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String? subtitle;

  const _StatItem({
    required this.icon,
    required this.label,
    required this.value,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Row(
        children: [
          Icon(icon, color: AppColors.primary, size: 22),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                subtitle != null ? '$label\n$subtitle' : label,
                style: TextStyle(
                  color: ThemeColors.textSecondary(context).withOpacity(0.55),
                  fontSize: 11,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LogCard extends StatelessWidget {
  final HoldLogEntry entry;

  const _LogCard({required this.entry});

  @override
  Widget build(BuildContext context) {
    final isHold = entry.isHold;
    final color = isHold ? const Color(0xFF42A5F5) : AppColors.primary;
    final bgColor = isHold
        ? const Color(0xFF1565C0).withOpacity(0.1)
        : AppColors.primary.withOpacity(0.08);
    final borderColor = isHold
        ? const Color(0xFF42A5F5).withOpacity(0.3)
        : AppColors.primary.withOpacity(0.2);
    final icon = isHold ? Icons.pause_circle_outline : Icons.play_circle_outline;
    final label = isHold ? 'Auto-irrigation paused' : 'Auto-irrigation resumed';

    final dateStr = DateFormat('d MMM yyyy').format(entry.timestamp);
    final timeStr = DateFormat('h:mm a').format(entry.timestamp);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: ThemeColors.textPrimary(context),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  entry.reason,
                  style: TextStyle(
                    color: ThemeColors.textSecondary(context).withOpacity(0.6),
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    _Chip(
                      icon: Icons.calendar_today_outlined,
                      label: '$dateStr · $timeStr',
                    ),
                    _Chip(
                      icon: Icons.water_drop_outlined,
                      label: 'Soil min was ${entry.originalSoilMin}%',
                    ),
                    if (!isHold && entry.durationMinutes != null)
                      _Chip(
                        icon: Icons.timer_outlined,
                        label: 'Held for ${entry.durationLabel}',
                        highlight: true,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool highlight;

  const _Chip({required this.icon, required this.label, this.highlight = false});

  @override
  Widget build(BuildContext context) {
    final color = highlight
        ? AppColors.primary
        : ThemeColors.textSecondary(context).withOpacity(0.45);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 11, color: color),
        const SizedBox(width: 3),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: color,
            fontWeight: highlight ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ],
    );
  }
}
