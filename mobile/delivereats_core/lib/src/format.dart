import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// "R 1 234,50" the South African way, same as the website.
String rand(num amount) {
  final text = NumberFormat('#,##0.00', 'en_US').format(amount).replaceAll(',', ' ').replaceAll('.', ',');
  return 'R $text';
}

/// "Today, 14:05" / "Yesterday, 09:30" / "12 Nov, 18:20"
String when(DateTime time) {
  final now = DateTime.now();
  final clock = DateFormat('HH:mm').format(time);
  final day = DateTime(time.year, time.month, time.day);
  final today = DateTime(now.year, now.month, now.day);
  if (day == today) return 'Today, $clock';
  if (day == today.subtract(const Duration(days: 1))) return 'Yesterday, $clock';
  return '${DateFormat(time.year == now.year ? 'd MMM' : 'd MMM y').format(time)}, $clock';
}

/// "0721234567" -> "072 123 4567", "+27721234567" -> "+27 72 123 4567"
String formatPhone(String? number) {
  final digits = (number ?? '').replaceAll(RegExp(r'[^\d+]'), '');
  if (RegExp(r'^0\d{9}$').hasMatch(digits)) return '${digits.substring(0, 3)} ${digits.substring(3, 6)} ${digits.substring(6)}';
  if (RegExp(r'^\+27\d{9}$').hasMatch(digits)) {
    return '+27 ${digits.substring(3, 5)} ${digits.substring(5, 8)} ${digits.substring(8)}';
  }
  return number ?? '';
}

/// How an order status reads, and its colour.
class StatusLook {
  const StatusLook(this.label, this.color);
  final String label;
  final Color color;
}

StatusLook statusLook(String status) => switch (status) {
      'pending' => const StatusLook('Placed', Color(0xFFEA580C)),
      'accepted' || 'preparing' => const StatusLook('Being prepared', Color(0xFF2563EB)),
      'waiting_for_driver' => const StatusLook('Waiting for driver', Color(0xFFCA8A04)),
      'ready' => const StatusLook('Ready for pickup', Color(0xFF16A34A)),
      'picked_up' => const StatusLook('On the way', Color(0xFF16A34A)),
      'delivered' => const StatusLook('Delivered', Color(0xFF6B7280)),
      'cancelled' => const StatusLook('Cancelled', Color(0xFFDC2626)),
      _ => StatusLook(status.replaceAll('_', ' '), const Color(0xFF6B7280)),
    };

/// "22:00" -> "10:00 PM", like the website (empty for nothing)
String clock(String? hhmm) {
  final match = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(hhmm ?? '');
  if (match == null) return hhmm ?? '';
  final hour = int.parse(match.group(1)!);
  final suffix = hour < 12 ? 'AM' : 'PM';
  final twelve = hour % 12 == 0 ? 12 : hour % 12;
  return '$twelve:${match.group(2)} $suffix';
}

String itemCount(int n) => '$n ${n == 1 ? 'item' : 'items'}';
