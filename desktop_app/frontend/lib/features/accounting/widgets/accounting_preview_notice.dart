import 'package:flutter/material.dart';

class AccountingPreviewNotice extends StatelessWidget {
  const AccountingPreviewNotice({super.key});
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity, color: const Color(0xFFFFF3D6),
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
    child: const Row(children: [Icon(Icons.science_outlined, size: 20), SizedBox(width: 10),
      Expanded(child: Text('Accounting preview | Sample / session data only | Not saved to the database'))]),
  );
}
