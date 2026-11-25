import 'package:flutter/material.dart';

/// Glyph for a legacy payment-method type (Cash/Bank/Card/E-wallet).
///
/// Cash is the fallback: the bank glyph belongs to ledger accounts — the Home
/// account button and account rows — never to an unspecified payment method.
IconData paymentIconForType(String type) => switch (type) {
      'cash' => Icons.money_outlined,
      'bank' => Icons.account_balance_outlined,
      'card' => Icons.credit_card_outlined,
      'wallet' => Icons.account_balance_wallet_outlined,
      'other' => Icons.account_circle_outlined,
      _ => Icons.money_outlined,
    };
