import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../services/database_service.dart';
import '../../services/tts_service.dart';
import '../../services/app_state.dart';
import '../../utils/app_feedback.dart';

class OperationsScreen extends StatelessWidget {
  const OperationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final db = Provider.of<DatabaseService>(context);
    final tts = Provider.of<TTSService>(context, listen: false);
    final appState = Provider.of<AppState>(context);
    final NumberFormat currencyFormat = NumberFormat.currency(
      locale: 'fr_FR',
      symbol: 'CFA',
      decimalDigits: 0,
    );

    return Scaffold(
      appBar: AppBar(title: const Text("I ka jagow bɛ")),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.getTransactions(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            debugPrint('[UI:operations] stream failed: ${snapshot.error}');
            return const Center(
              child: Text(
                'Jago kunnafoniw ma se ka sɔrɔ.',
                style: TextStyle(color: Colors.red),
              ),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.receipt_long, size: 64, color: Colors.grey),
                  SizedBox(height: 16),
                  Text(
                    "I ma jago kɛ fɔlɔ.",
                    style: TextStyle(color: Colors.grey, fontSize: 16),
                  ),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.only(
              bottom: 80,
              left: 16,
              right: 16,
              top: 8,
            ),
            itemCount: snapshot.data!.docs.length,
            itemBuilder: (context, index) {
              var doc = snapshot.data!.docs[index];
              final data = doc.data();

              String summary = data['summary'] ?? 'Unknown Operation';
              String messageToSpeak =
                  data['messageToSpeak'] ?? 'Unknown Operation';
              int amount = data['amount']?.toInt() ?? 0;
              bool isIncoming = data['type'] == 'incoming';
              DateTime? date =
                  data['timestamp'] != null
                      ? (data['timestamp'] as Timestamp).toDate()
                      : null;

              // Check if this is the transaction we just made via Voice Command
              bool isHighlighted = doc.id == appState.highlightedTransactionId;

              return Card(
                elevation: isHighlighted ? 4 : 2,
                margin: const EdgeInsets.only(bottom: 12),
                // Add a blue tint and border if highlighted
                color: isHighlighted ? Colors.blue.shade50 : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side:
                      isHighlighted
                          ? const BorderSide(color: Colors.blue, width: 2)
                          : BorderSide.none,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color:
                              isIncoming
                                  ? Colors.green.shade100
                                  : Colors.red.shade100,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          isIncoming ? Icons.south_west : Icons.north_east,
                          color:
                              isIncoming
                                  ? Colors.green.shade700
                                  : Colors.red.shade700,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              summary,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            if (date != null)
                              Text(
                                DateFormat('dd MMM yyyy • HH:mm').format(date),
                                style: const TextStyle(
                                  color: Colors.grey,
                                  fontSize: 12,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            "${isIncoming ? '+' : '-'}${currencyFormat.format(amount)}",
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color:
                                  isIncoming
                                      ? Colors.green.shade700
                                      : Colors.red.shade700,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.volume_up,
                              color: Colors.blue,
                            ),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed:
                                () => AppFeedback.speak(
                                  context,
                                  tts,
                                  messageToSpeak,
                                ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
