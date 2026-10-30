import 'package:flutter/material.dart';

/// Placeholder activity for the dashboard until the transactions API exists.
/// Delete this file and load real data in [HomeCubit] when payments go live.
class SampleTransaction {
  const SampleTransaction({
    required this.title,
    required this.category,
    required this.icon,
    required this.amount,
    required this.daysAgo,
  });

  final String title;
  final String category;
  final IconData icon;

  /// Positive is money in, negative is money out.
  final double amount;
  final int daysAgo;

  bool get isCredit => amount > 0;
}

const sampleTransactions = <SampleTransaction>[
  SampleTransaction(title: 'Salary', category: 'Income', icon: Icons.work_outline, amount: 2450.00, daysAgo: 0),
  SampleTransaction(
    title: 'Spar Supermarket',
    category: 'Groceries',
    icon: Icons.shopping_basket_outlined,
    amount: -86.40,
    daysAgo: 1,
  ),
  SampleTransaction(
    title: 'Netflix',
    category: 'Subscriptions',
    icon: Icons.play_circle_outline,
    amount: -15.99,
    daysAgo: 2,
  ),
  SampleTransaction(
    title: 'Transfer from Tariro',
    category: 'Transfer',
    icon: Icons.south_west,
    amount: 120.00,
    daysAgo: 3,
  ),
  SampleTransaction(title: 'Uber', category: 'Transport', icon: Icons.local_taxi_outlined, amount: -12.50, daysAgo: 4),
  SampleTransaction(
    title: 'Electricity token',
    category: 'Bills',
    icon: Icons.bolt_outlined,
    amount: -40.00,
    daysAgo: 6,
  ),
];
