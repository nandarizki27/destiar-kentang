class PrinterConfig {
  const PrinterConfig({
    this.printer1Name, this.printer1Address,
    this.printer2Name, this.printer2Address,
  });
  const PrinterConfig.empty()
      : printer1Name = null, printer1Address = null,
        printer2Name = null, printer2Address = null;

  final String? printer1Name;
  final String? printer1Address;
  final String? printer2Name;
  final String? printer2Address;

  bool get hasPrinter1 => printer1Address != null && printer1Address!.isNotEmpty;
  bool get hasPrinter2 => printer2Address != null && printer2Address!.isNotEmpty;

  PrinterConfig copyWith({
    String? printer1Name, String? printer1Address, bool clearPrinter1 = false,
    String? printer2Name, String? printer2Address, bool clearPrinter2 = false,
  }) {
    return PrinterConfig(
      printer1Name: clearPrinter1 ? null : (printer1Name ?? this.printer1Name),
      printer1Address: clearPrinter1 ? null : (printer1Address ?? this.printer1Address),
      printer2Name: clearPrinter2 ? null : (printer2Name ?? this.printer2Name),
      printer2Address: clearPrinter2 ? null : (printer2Address ?? this.printer2Address),
    );
  }

  Map<String, String?> toMap() => {
    'printer1_name': printer1Name, 'printer1_address': printer1Address,
    'printer2_name': printer2Name, 'printer2_address': printer2Address,
  };

  factory PrinterConfig.fromMap(Map<String, String?> map) => PrinterConfig(
    printer1Name: map['printer1_name'], printer1Address: map['printer1_address'],
    printer2Name: map['printer2_name'], printer2Address: map['printer2_address'],
  );
}
