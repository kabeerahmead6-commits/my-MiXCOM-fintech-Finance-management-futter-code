import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

// === உங்கள் Supabase விவரங்களை இங்கே நிரப்பவும் ===
const String kFinanceBaseUrl = 'https://bwowvsrcehixusbkhctv.supabase.co';
const String kFinancePublicKey = 'sb_publishable_ohZfbMRrAR2GwR-GtytDhA_WZ0ZknTK';

const Color kNavy = Color(0xFF0E236B);
const Color kRoyalBlue = Color(0xFF1D3587);
const Color kBrandRed = Color(0xFFD32F2F);
const Color kSoftBg = Color(0xFFF5F6FA);
const Color kGold = Color(0xFFD4AF37);
const Color kGreen = Color(0xFF2E7D32);
const Color kAmber = Color(0xFFEF6C00);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MixcomFinanceApp());
}

class MixcomFinanceApp extends StatelessWidget {
  const MixcomFinanceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MiXCOM Finance & P&L',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: kRoyalBlue),
        scaffoldBackgroundColor: kSoftBg,
      ),
      home: const FinanceDashboardScreen(),
    );
  }
}

class FinanceTxnRecord {
  final String id;
  final String refId;
  final String role; // DISTRIBUTOR | AGENT | CUSTOMER
  final String actorId;
  final String category;
  final String title;
  final double amount;
  final String txnType; // CREDIT | DEBIT
  final double grossFee;
  final double commissionGiven;
  final double gatewayCost;
  final String commissionStatus; // PENDING | SETTLED
  final String status; // SUCCESS | PENDING | FAILED

  const FinanceTxnRecord({
    required this.id,
    required this.refId,
    required this.role,
    required this.actorId,
    required this.category,
    required this.title,
    required this.amount,
    required this.txnType,
    this.grossFee = 0.0,
    this.commissionGiven = 0.0,
    this.gatewayCost = 0.0,
    this.commissionStatus = 'SETTLED',
    this.status = 'SUCCESS',
  });

  double get netProfit => grossFee - commissionGiven - gatewayCost;

  FinanceTxnRecord copyWith({
    String? commissionStatus,
    String? status,
  }) {
    return FinanceTxnRecord(
      id: id,
      refId: refId,
      role: role,
      actorId: actorId,
      category: category,
      title: title,
      amount: amount,
      txnType: txnType,
      grossFee: grossFee,
      commissionGiven: commissionGiven,
      gatewayCost: gatewayCost,
      commissionStatus: commissionStatus ?? this.commissionStatus,
      status: status ?? this.status,
    );
  }
}

class FinanceBackend {
  static Map<String, String> get _headers => {
        'apikey': kFinancePublicKey,
        'Authorization': 'Bearer $kFinancePublicKey',
        'Content-Type': 'application/json',
      };

  static String _inferRole(Map<String, dynamic> row) {
    final rawRole = (row['role'] ?? row['user_role'] ?? '').toString().toUpperCase().trim();
    if (rawRole.contains('DIST')) return 'DISTRIBUTOR';
    if (rawRole.contains('AGENT')) return 'AGENT';
    if (rawRole.contains('CUST')) return 'CUSTOMER';

    final actor = (row['customer_id'] ?? row['user_id'] ?? row['actor_id'] ?? '').toString().toUpperCase();
    if (actor.startsWith('MXD') || actor.startsWith('DIST')) return 'DISTRIBUTOR';
    if (actor.startsWith('MXA') || actor.startsWith('AGT')) return 'AGENT';
    return 'CUSTOMER';
  }

  static Future<List<FinanceTxnRecord>> fetchAllFinanceTxns() async {
    // முதலில் finance_ledger table இருந்தால் அதை எடுக்க முயற்சிக்கும்; இல்லை என்றால் customer_txns-ஐ fallback-ஆக எடுக்கும்
    try {
      final fRes = await http.get(
        Uri.parse('$kFinanceBaseUrl/rest/v1/finance_ledger?order=created_at.desc&limit=100'),
        headers: _headers,
      );
      if (fRes.statusCode >= 200 && fRes.statusCode < 300) {
        final List rows = jsonDecode(fRes.body);
        if (rows.isNotEmpty) {
          return rows.map((item) => _mapRow(item as Map<String, dynamic>)).toList();
        }
      }
    } catch (_) {}

    try {
      final cRes = await http.get(
        Uri.parse('$kFinanceBaseUrl/rest/v1/customer_txns?order=created_at.desc&limit=100'),
        headers: _headers,
      );
      if (cRes.statusCode >= 200 && cRes.statusCode < 300) {
        final List rows = jsonDecode(cRes.body);
        return rows.map((item) => _mapRow(item as Map<String, dynamic>)).toList();
      }
    } catch (_) {}

    return [];
  }

  static FinanceTxnRecord _mapRow(Map<String, dynamic> row) {
    final amount = double.tryParse((row['amount'] ?? 0).toString()) ?? 0.0;
    final role = _inferRole(row);

    // DB-ல் gross_fee / commission_given / gateway_cost இல்லாவிட்டால் role/amount அடிப்படையில் மதிப்பீடு
    final defaultFee = amount * 0.015;
    final defaultComm = role == 'DISTRIBUTOR'
        ? amount * 0.004
        : role == 'AGENT'
            ? amount * 0.008
            : amount * 0.002;
    final defaultGateway = amount * 0.003;

    return FinanceTxnRecord(
      id: (row['id'] ?? row['txn_ref'] ?? '').toString(),
      refId: (row['txn_ref'] ?? row['ref_id'] ?? 'FIN-TXN').toString(),
      role: role,
      actorId: (row['customer_id'] ?? row['user_id'] ?? row['actor_id'] ?? 'USER').toString(),
      category: (row['category'] ?? 'FINANCIAL').toString(),
      title: (row['title'] ?? 'Financial Transaction').toString(),
      amount: amount,
      txnType: (row['txn_type'] ?? 'CREDIT').toString().toUpperCase(),
      grossFee: double.tryParse((row['gross_fee'] ?? defaultFee).toString()) ?? defaultFee,
      commissionGiven: double.tryParse((row['commission_given'] ?? defaultComm).toString()) ?? defaultComm,
      gatewayCost: double.tryParse((row['gateway_cost'] ?? defaultGateway).toString()) ?? defaultGateway,
      commissionStatus: (row['commission_status'] ?? 'PENDING').toString().toUpperCase(),
      status: (row['status'] ?? 'SUCCESS').toString().toUpperCase(),
    );
  }

  static Future<void> saveFinanceEntry(FinanceTxnRecord rec) async {
    try {
      await http.post(
        Uri.parse('$kFinanceBaseUrl/rest/v1/finance_ledger'),
        headers: {
          ..._headers,
          'Prefer': 'return=minimal',
        },
        body: jsonEncode({
          'txn_ref': rec.refId,
          'role': rec.role,
          'actor_id': rec.actorId,
          'category': rec.category,
          'title': rec.title,
          'amount': rec.amount,
          'txn_type': rec.txnType,
          'gross_fee': rec.grossFee,
          'commission_given': rec.commissionGiven,
          'gateway_cost': rec.gatewayCost,
          'commission_status': rec.commissionStatus,
          'status': rec.status,
        }),
      );
    } catch (_) {}
  }

  static Future<void> markCommissionSettled(FinanceTxnRecord rec) async {
    try {
      await http.patch(
        Uri.parse('$kFinanceBaseUrl/rest/v1/finance_ledger?txn_ref=eq.${rec.refId}'),
        headers: {
          ..._headers,
          'Prefer': 'return=minimal',
        },
        body: jsonEncode({'commission_status': 'SETTLED'}),
      );
    } catch (_) {}
  }
}

class FinanceDashboardScreen extends StatefulWidget {
  const FinanceDashboardScreen({super.key});

  @override
  State<FinanceDashboardScreen> createState() => _FinanceDashboardScreenState();
}

class _FinanceDashboardScreenState extends State<FinanceDashboardScreen> {
  int _tabIndex = 0;
  String _selectedRole = 'ALL';
  bool _loading = false;
  List<FinanceTxnRecord> _records = [];

  @override
  void initState() {
    super.initState();
    _loadData(showToast: false);
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _loadData({bool showToast = true}) async {
    setState(() => _loading = true);
    final list = await FinanceBackend.fetchAllFinanceTxns();
    if (!mounted) return;
    setState(() {
      _records = list;
      _loading = false;
    });
    if (showToast) {
      _showSnack('Finance & P&L synced (${list.length} records)');
    }
  }

  List<FinanceTxnRecord> get _filteredRecords {
    if (_selectedRole == 'ALL') return _records;
    return _records.where((r) => r.role == _selectedRole).toList();
  }

  double get _totalVolume => _records.fold(0.0, (sum, r) => sum + r.amount);
  double get _totalGrossFee => _records.fold(0.0, (sum, r) => sum + r.grossFee);
  double get _totalCommission => _records.fold(0.0, (sum, r) => sum + r.commissionGiven);
  double get _totalGatewayCost => _records.fold(0.0, (sum, r) => sum + r.gatewayCost);
  double get _netProfitOrLoss => _totalGrossFee - _totalCommission - _totalGatewayCost;

  double _roleVolume(String role) =>
      _records.where((r) => r.role == role).fold(0.0, (s, r) => s + r.amount);

  double _roleCommission(String role) =>
      _records.where((r) => r.role == role).fold(0.0, (s, r) => s + r.commissionGiven);

  double get _pendingCommission => _records
      .where((r) => r.commissionStatus != 'SETTLED')
      .fold(0.0, (s, r) => s + r.commissionGiven);

  double get _settledCommission => _records
      .where((r) => r.commissionStatus == 'SETTLED')
      .fold(0.0, (s, r) => s + r.commissionGiven);

  void _copyValue(String label, String value) {
    Clipboard.setData(ClipboardData(text: value));
    _showSnack('$label copied');
  }

  void _showReceiptSheet(FinanceTxnRecord r) {
    final isCredit = r.txnType == 'CREDIT';
    final pnl = r.netProfit;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 16),
            Text(r.title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: kRoyalBlue)),
            const SizedBox(height: 6),
            Text(
              '${isCredit ? '+' : '-'} ₹${r.amount.toStringAsFixed(2)}',
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: isCredit ? kGreen : kBrandRed),
            ),
            const SizedBox(height: 6),
            Chip(
              label: Text('${r.role} • ${r.status}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
            ),
            const Divider(height: 22),
            _infoRow('Reference ID', r.refId),
            _infoRow('Role / Actor ID', '${r.role} (${r.actorId})'),
            _infoRow('Category', r.category),
            _infoRow('Gross Margin / Fee', '₹${r.grossFee.toStringAsFixed(2)}'),
            _infoRow('Commission Given', '₹${r.commissionGiven.toStringAsFixed(2)}'),
            _infoRow('Gateway / API Cost', '₹${r.gatewayCost.toStringAsFixed(2)}'),
            _infoRow(
              'Net P&L on Txn',
              '${pnl >= 0 ? '+' : '-'} ₹${pnl.abs().toStringAsFixed(2)}',
            ),
            _infoRow('Commission Status', r.commissionStatus),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _copyValue('Ref ID', r.refId),
                    icon: const Icon(Icons.copy, size: 16),
                    label: const Text('Copy Ref'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: ElevatedButton.styleFrom(backgroundColor: kRoyalBlue, foregroundColor: Colors.white),
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              v,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.black87),
            ),
          ),
        ],
      ),
    );
  }

  void _openAddFinanceEntrySheet() {
    final actorCtrl = TextEditingController(text: 'MXA-200001');
    final titleCtrl = TextEditingController(text: 'Service Commission / Settlement');
    final amtCtrl = TextEditingController(text: '1000');
    final feeCtrl = TextEditingController(text: '25');
    final commCtrl = TextEditingController(text: '10');
    final gwCtrl = TextEditingController(text: '3');
    String role = 'AGENT';
    String txnType = 'CREDIT';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(18, 18, 18, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Record Finance / P&L Entry', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: kRoyalBlue)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: ['DISTRIBUTOR', 'AGENT', 'CUSTOMER'].map((r) {
                    return ChoiceChip(
                      label: Text(r, style: const TextStyle(fontSize: 11)),
                      selected: role == r,
                      onSelected: (_) => setSheetState(() => role = r),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: ['CREDIT', 'DEBIT'].map((t) {
                    return ChoiceChip(
                      label: Text(t, style: const TextStyle(fontSize: 11)),
                      selected: txnType == t,
                      onSelected: (_) => setSheetState(() => txnType = t),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: actorCtrl,
                  decoration: const InputDecoration(labelText: 'Actor / User ID', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Particulars / Description', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amtCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Transaction Amount (₹)', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: feeCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Gross Fee (₹)', border: OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: commCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Commission (₹)', border: OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: gwCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Gateway Cost (₹)', border: OutlineInputBorder()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () async {
                      final amt = double.tryParse(amtCtrl.text.trim()) ?? 0.0;
                      if (amt <= 0) {
                        _showSnack('Enter valid amount');
                        return;
                      }
                      final randNum = 100000 + Random().nextInt(899999);
                      final rec = FinanceTxnRecord(
                        id: 'FIN-$randNum',
                        refId: 'FIN-$randNum',
                        role: role,
                        actorId: actorCtrl.text.trim().isEmpty ? 'USER' : actorCtrl.text.trim().toUpperCase(),
                        category: 'FINANCE_LEDGER',
                        title: titleCtrl.text.trim().isEmpty ? 'Finance Entry' : titleCtrl.text.trim(),
                        amount: amt,
                        txnType: txnType,
                        grossFee: double.tryParse(feeCtrl.text.trim()) ?? 0.0,
                        commissionGiven: double.tryParse(commCtrl.text.trim()) ?? 0.0,
                        gatewayCost: double.tryParse(gwCtrl.text.trim()) ?? 0.0,
                        commissionStatus: 'PENDING',
                      );
                      Navigator.pop(ctx);
                      setState(() => _records = [rec, ..._records]);
                      await FinanceBackend.saveFinanceEntry(rec);
                      _showSnack('Finance entry recorded (${rec.refId})');
                    },
                    style: ElevatedButton.styleFrom(backgroundColor: kRoyalBlue, foregroundColor: Colors.white),
                    child: const Text('Save to Finance Ledger', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tabs = [
      _buildPnlTab(),
      _buildRoleTransactionsTab(),
      _buildCommissionsTab(),
      _buildLedgerSummaryTab(),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: kNavy,
        foregroundColor: Colors.white,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('MiXCOM Finance & P&L', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
            Text('Distributor • Agent • Customer Financial Control', style: TextStyle(fontSize: 11, color: Colors.white70)),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _openAddFinanceEntrySheet,
            icon: const Icon(Icons.add_card),
            tooltip: 'Add Finance Entry',
          ),
          IconButton(
            onPressed: () => _loadData(showToast: true),
            icon: const Icon(Icons.refresh),
            tooltip: 'Sync',
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(child: tabs[_tabIndex]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.analytics_outlined), label: 'P&L'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'Role Txns'),
          NavigationDestination(icon: Icon(Icons.percent), label: 'Commissions'),
          NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), label: 'Roles'),
        ],
      ),
    );
  }

  Widget _buildPnlTab() {
    final isProfit = _netProfitOrLoss >= 0;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [kNavy, kRoyalBlue]),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isProfit ? 'NET PROFIT (P&L)' : 'NET LOSS (P&L)',
                style: const TextStyle(color: kGold, fontWeight: FontWeight.w800, fontSize: 12),
              ),
              const SizedBox(height: 6),
              Text(
                '${isProfit ? '+' : '-'} ₹${_netProfitOrLoss.abs().toStringAsFixed(2)}',
                style: TextStyle(
                  color: isProfit ? const Color(0xFFA5D6A7) : const Color(0xFFEF9A9A),
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Total Financial Volume: ₹${_totalVolume.toStringAsFixed(2)} • ${_records.length} Txns',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 1.55,
          children: [
            _MetricCard(title: 'Gross Fee / Margin', value: '₹${_totalGrossFee.toStringAsFixed(2)}', color: kGreen),
            _MetricCard(title: 'Commissions Paid/Due', value: '₹${_totalCommission.toStringAsFixed(2)}', color: kAmber),
            _MetricCard(title: 'Gateway / API Cost', value: '₹${_totalGatewayCost.toStringAsFixed(2)}', color: kBrandRed),
            _MetricCard(title: 'Pending Commission', value: '₹${_pendingCommission.toStringAsFixed(2)}', color: kRoyalBlue),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Role-Wise Financial Volume', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: kRoyalBlue)),
                const SizedBox(height: 10),
                _infoRow('Distributor Volume', '₹${_roleVolume('DISTRIBUTOR').toStringAsFixed(2)}'),
                _infoRow('Agent Volume', '₹${_roleVolume('AGENT').toStringAsFixed(2)}'),
                _infoRow('Customer Volume', '₹${_roleVolume('CUSTOMER').toStringAsFixed(2)}'),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRoleTransactionsTab() {
    final items = _filteredRecords;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ['ALL', 'DISTRIBUTOR', 'AGENT', 'CUSTOMER'].map((role) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(role, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    selected: _selectedRole == role,
                    onSelected: (_) => setState(() => _selectedRole = role),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? const Center(child: Text('No transactions for this filter.', style: TextStyle(color: Colors.grey)))
              : ListView.separated(
                  padding: const EdgeInsets.all(14),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, idx) {
                    final r = items[idx];
                    final isCredit = r.txnType == 'CREDIT';
                    return Card(
                      color: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      child: ListTile(
                        onTap: () => _showReceiptSheet(r),
                        leading: CircleAvatar(
                          backgroundColor: (isCredit ? kGreen : kBrandRed).withOpacity(0.12),
                          child: Icon(isCredit ? Icons.south_west : Icons.north_east, color: isCredit ? kGreen : kBrandRed),
                        ),
                        title: Text(r.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        subtitle: Text('${r.role} • ${r.actorId} • ${r.refId}', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${isCredit ? '+' : '-'} ₹${r.amount.toStringAsFixed(2)}',
                              style: TextStyle(fontWeight: FontWeight.w800, color: isCredit ? kGreen : kBrandRed, fontSize: 13),
                            ),
                            Text('P&L: ₹${r.netProfit.toStringAsFixed(2)}', style: const TextStyle(fontSize: 10, color: Colors.grey)),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildCommissionsTab() {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Commission Summary', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: kRoyalBlue)),
                const SizedBox(height: 10),
                _infoRow('Distributor Commission', '₹${_roleCommission('DISTRIBUTOR').toStringAsFixed(2)}'),
                _infoRow('Agent Commission', '₹${_roleCommission('AGENT').toStringAsFixed(2)}'),
                _infoRow('Customer Cashback / Comm.', '₹${_roleCommission('CUSTOMER').toStringAsFixed(2)}'),
                const Divider(),
                _infoRow('Pending Payout', '₹${_pendingCommission.toStringAsFixed(2)}'),
                _infoRow('Settled Payout', '₹${_settledCommission.toStringAsFixed(2)}'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        ..._records.map((r) {
          final isSettled = r.commissionStatus == 'SETTLED';
          return Card(
            color: Colors.white,
            margin: const EdgeInsets.only(bottom: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: ListTile(
              onTap: () => _showReceiptSheet(r),
              title: Text('${r.role} • ${r.actorId}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              subtitle: Text('${r.refId} • Comm: ₹${r.commissionGiven.toStringAsFixed(2)}', style: const TextStyle(fontSize: 11)),
              trailing: isSettled
                  ? const Chip(label: Text('SETTLED', style: TextStyle(fontSize: 10, color: kGreen, fontWeight: FontWeight.bold)))
                  : TextButton(
                      onPressed: () async {
                        final idx = _records.indexWhere((x) => x.refId == r.refId);
                        if (idx != -1) {
                          setState(() {
                            _records[idx] = _records[idx].copyWith(commissionStatus: 'SETTLED');
                          });
                        }
                        await FinanceBackend.markCommissionSettled(r);
                        _showSnack('Commission marked SETTLED for ${r.refId}');
                      },
                      child: const Text('Settle', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildLedgerSummaryTab() {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        _RoleBreakdownCard(
          roleTitle: 'Distributor Network',
          tag: 'DISTRIBUTOR',
          volume: _roleVolume('DISTRIBUTOR'),
          commission: _roleCommission('DISTRIBUTOR'),
          onViewTxns: () {
            setState(() {
              _selectedRole = 'DISTRIBUTOR';
              _tabIndex = 1;
            });
          },
        ),
        const SizedBox(height: 12),
        _RoleBreakdownCard(
          roleTitle: 'Agent Network',
          tag: 'AGENT',
          volume: _roleVolume('AGENT'),
          commission: _roleCommission('AGENT'),
          onViewTxns: () {
            setState(() {
              _selectedRole = 'AGENT';
              _tabIndex = 1;
            });
          },
        ),
        const SizedBox(height: 12),
        _RoleBreakdownCard(
          roleTitle: 'Individual Customers',
          tag: 'CUSTOMER',
          volume: _roleVolume('CUSTOMER'),
          commission: _roleCommission('CUSTOMER'),
          onViewTxns: () {
            setState(() {
              _selectedRole = 'CUSTOMER';
              _tabIndex = 1;
            });
          },
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String title;
  final String value;
  final Color color;

  const _MetricCard({required this.title, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(title, style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: color)),
          ],
        ),
      ),
    );
  }
}

class _RoleBreakdownCard extends StatelessWidget {
  final String roleTitle;
  final String tag;
  final double volume;
  final double commission;
  final VoidCallback onViewTxns;

  const _RoleBreakdownCard({
    required this.roleTitle,
    required this.tag,
    required this.volume,
    required this.commission,
    required this.onViewTxns,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(roleTitle, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: kRoyalBlue)),
                Chip(label: Text(tag, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
              ],
            ),
            const SizedBox(height: 8),
            Text('Total Volume: ₹${volume.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            Text('Commission: ₹${commission.toStringAsFixed(2)}', style: const TextStyle(fontSize: 13, color: Colors.grey)),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: onViewTxns,
              child: const Text('View Role Transactions'),
            ),
          ],
        ),
      ),
    );
  }
}
