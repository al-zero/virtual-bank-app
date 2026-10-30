import 'package:flutter/material.dart';

/// Placeholder people and bills for the dashboard and Payments tab until the payments API
/// exists. Everything shown from here is tagged "Sample" in the UI.

class SamplePerson {
  const SamplePerson(this.name, this.bank);

  final String name;
  final String bank;

  String get firstName => name.split(' ').first;
}

const samplePeople = <SamplePerson>[
  SamplePerson('Tariro Chikwanha', 'Virtual Bank'),
  SamplePerson('Mum', 'CBZ'),
  SamplePerson('Tendai Ncube', 'Steward Bank'),
  SamplePerson('Landlord', 'FBC'),
  SamplePerson('Farai Dube', 'Virtual Bank'),
];

class SampleBill {
  const SampleBill({required this.title, required this.icon, required this.amount, required this.dueInDays});

  final String title;
  final IconData icon;
  final double amount;
  final int dueInDays;
}

const sampleBills = <SampleBill>[
  SampleBill(title: 'Rent', icon: Icons.home_work_outlined, amount: 450, dueInDays: 2),
  SampleBill(title: 'DStv Compact', icon: Icons.tv_rounded, amount: 39, dueInDays: 5),
  SampleBill(title: 'School fees', icon: Icons.school_outlined, amount: 220, dueInDays: 12),
];
