import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../services/database_service.dart';
import '../../services/app_state.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  Widget _buildWalletCard(BuildContext context, Map<String, dynamic> userData) {
    final appState = Provider.of<AppState>(context);
    final NumberFormat currencyFormat = NumberFormat.currency(
      locale: 'fr_FR',
      symbol: 'CFA',
      decimalDigits: 0,
    );

    final double balance = (userData['balance'] as num?)?.toDouble() ?? 0;
    final String accNumber = userData['accountNumber'] ?? 'XXXX XXXX XXXX XXXX';
    final formattedAcc = accNumber.replaceAllMapped(
      RegExp(r".{4}"),
      (match) => "${match.group(0)} ",
    );

    return Container(
      margin: const EdgeInsets.all(16.0),
      padding: const EdgeInsets.all(20.0),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.blue.shade800, Colors.blue.shade500],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                "Wari jate",
                style: TextStyle(color: Colors.white70, fontSize: 16),
              ),
              IconButton(
                icon: Icon(
                  appState.obscureBalance
                      ? Icons.visibility_off
                      : Icons.visibility,
                  color: Colors.white,
                ),
                onPressed: () => appState.toggleBalance(),
              ),
            ],
          ),
          Text(
            appState.obscureBalance
                ? "•••••••• CFA"
                : currencyFormat.format(balance),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 32,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            "Kɔnti nimɔrɔ",
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
          Text(
            formattedAcc,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              letterSpacing: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final db = Provider.of<DatabaseService>(context);

    return Scaffold(
      appBar: AppBar(title: const Text("I bissimila 👋"), elevation: 0),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 80),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: db.getUserData(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(16.0),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  debugPrint('[UI:home] user stream failed: ${snapshot.error}');
                }
                final userData = snapshot.data?.data();
                if (snapshot.hasError || userData == null) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Wari jate ma se ka sɔrɔ.'),
                  );
                }
                return _buildWalletCard(context, userData);
              },
            ),

            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              child: Text(
                "I ka jago labanw",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),

            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: db.getTransactions(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  debugPrint(
                    '[UI:home] transaction stream failed: ${snapshot.error}',
                  );
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Jago kunnafoniw ma se ka sɔrɔ.'),
                  );
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(16.0),
                    child: Text(
                      "I ma jago kɛ fɔlɔ",
                      style: TextStyle(color: Colors.grey),
                    ),
                  );
                }

                final recentDocs = snapshot.data!.docs.take(5).toList();

                return ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: recentDocs.length,
                  itemBuilder: (context, index) {
                    final data = recentDocs[index].data();
                    String summary = data['summary'] ?? 'Unknown Operation';
                    bool isIncoming = data['type'] == 'incoming';

                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor:
                            isIncoming
                                ? Colors.green.shade50
                                : Colors.red.shade50,
                        child: Icon(
                          isIncoming
                              ? Icons.arrow_downward
                              : Icons.arrow_upward,
                          color: isIncoming ? Colors.green : Colors.red,
                        ),
                      ),
                      title: Text(
                        summary,
                        style: const TextStyle(fontSize: 14),
                      ),
                      subtitle: Text(
                        data['timestamp'] != null
                            ? DateFormat(
                              'dd/MM/yyyy HH:mm',
                            ).format((data['timestamp'] as Timestamp).toDate())
                            : '',
                        style: const TextStyle(fontSize: 12),
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
