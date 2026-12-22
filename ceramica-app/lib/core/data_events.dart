import 'package:flutter/foundation.dart';

enum DataTopic { products, sales, clients, finance }

class DataEvents extends ChangeNotifier {
  final Set<DataTopic> lastTopics = {};
  int version = 0;

  void changed(Iterable<DataTopic> topics) {
    lastTopics
      ..clear()
      ..addAll(topics);
    version++;
    notifyListeners();
  }

  bool touches(Set<DataTopic> topics) => lastTopics.any(topics.contains);
}
