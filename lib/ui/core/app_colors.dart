import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/config/app_mode.dart';

/// Global reactive state holding the active POS business mode (Retail vs FnB).
class AppThemeState {
  static final ValueNotifier<PosBusinessMode> currentMode =
      ValueNotifier<PosBusinessMode>(PosBusinessMode.retail);

  static PosBusinessMode get mode => currentMode.value;

  static Future<void> loadSavedMode({PosBusinessMode fallback = PosBusinessMode.retail}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('global_pos_mode');
      if (saved != null && saved.isNotEmpty) {
        currentMode.value = PosBusinessMode.fromString(saved);
        return;
      }
    } catch (_) {}
    currentMode.value = fallback;
  }

  static Future<void> setMode(PosBusinessMode newMode) async {
    currentMode.value = newMode;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('global_pos_mode', newMode.code);
    } catch (_) {}
  }
}

class AppColors {
  // Brand Palette: Official PAJ "Slate & Solar" Theme
  static const tropicalCyan = Color(0xFF56C5D0);     // Rich Tropical Cyan Base Canvas
  static const cyanHeader = Color(0xFF46BAC7);       // Topbar / Header Ribbon
  static const sunYellow = Color(0xFFFFE06A);        // Glowing Sun Yellow Accent, Price Pills, Checkout CTA
  static const sunYellowAmber = Color(0xFFFFD54F);   // Warm Amber Price Capsule

  // Brand Palette: Official Arawali Retail Theme
  static const arawaliRed = Color(0xFFDC2626);      // Primary Arawali Brand Red
  static const arawaliDarkRed = Color(0xFF991B1B);  // Deep Crimson Header
  static const arawaliOrange = Color(0xFFEA580C);   // Accent Orange / Highlight
  static const arawaliOrangeLight = Color(0xFFFFF7ED); // Soft Warm Orange Tint

  // Shared Structural High-Contrast Tokens
  static const deepSlate = Color(0xFF1E293B);       // Midnight Slate Console, Ticket Ledger, Inactive Buttons
  static const borderDark = Color(0xFF0F172A);      // High-contrast 2px dark border outline
  static const cartRow = Color(0xFF0F172A);         // Obsidian Cart Row
  static const cartRowBorder = Color(0xFF334155);   // Cart Item Border
  static const pureWhite = Color(0xFFFFFFFF);       // Clean Card Surface
  static const pitchBlack = Color(0xFF0F172A);      // High-Contrast Primary Text

  // Dynamic Theme Aliases
  static bool get isFnb => AppThemeState.mode.isFnb;

  static Color get background => isFnb ? tropicalCyan : const Color(0xFFF1F5F9);
  static Color get topbarBg => isFnb ? cyanHeader : arawaliDarkRed;
  static Color get cyanTopbar => topbarBg;
  static Color get cardSurface => pureWhite;
  static Color get ticketBackground => deepSlate;

  // Primary Action Accent
  static const primaryGreen = Color(0xFF16A34A);
  static const primaryRed = arawaliRed;
  static const accentPurple = Color(0xFF7C3AED);
  static const darkHeader = deepSlate;

  // Stock Status Badges
  static const stockInStock = Color(0xFF16A34A);
  static const stockLow = Color(0xFFD97706);
  static const stockOut = Color(0xFFDC2626);

  // Text
  static const textPrimary = pitchBlack;
  static const textSecondary = Color(0xFF64748B);
  static const textMuted = Color(0xFF94A3B8);
  static const textWhite = pureWhite;

  // Dividers & Borders
  static const border = borderDark;
  static const divider = borderDark;

  // Order Channels
  static Color get counterBg => isFnb ? sunYellow : arawaliOrange;
  static Color get counterText => isFnb ? pitchBlack : pureWhite;
  static Color get retailBg => isFnb ? sunYellow : arawaliOrange;
  static Color get retailText => isFnb ? pitchBlack : pureWhite;
  static Color get dineInBg => isFnb ? sunYellow : arawaliOrange;
  static Color get dineInText => isFnb ? pitchBlack : pureWhite;
  static const takeAwayBg = Color(0xFFFFF7ED);
  static const takeAwayText = Color(0xFFC2410C);
  static const grabFoodBg = Color(0xFFF0FDF4);
  static const grabFoodText = Color(0xFF15803D);
  static const shopeeFoodBg = Color(0xFFFFF1F2);
  static const shopeeFoodText = Color(0xFFBE123C);
}
