import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MealTrackerApp());
}

class MealTrackerApp extends StatelessWidget {
  const MealTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mess & Meal Tracker',
      theme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        useMaterial3: true,
      ),
      home: const MonthHomeScreen(),
    );
  }
}

class MonthRecord {
  final int id;
  final int year;
  final int month;

  MonthRecord({required this.id, required this.year, required this.month});

  String get key => '$year-${month.toString().padLeft(2, '0')}';

  int get daysInMonth => DateTime(year, month + 1, 0).day;
}

class MemberRecord {
  final int id;
  final int monthId;
  final String name;
  final double shopping;
  final double cashGiven;

  MemberRecord({
    required this.id,
    required this.monthId,
    required this.name,
    required this.shopping,
    required this.cashGiven,
  });

  double get totalContributed => shopping + cashGiven;
}

class AppDb {
  static Database? _db;

  static Future<Database> get instance async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dbPath, 'meal_tracker.db'),
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE months (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            year INTEGER NOT NULL,
            month INTEGER NOT NULL,
            UNIQUE(year, month)
          )
        ''');
        await db.execute('''
          CREATE TABLE members (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            month_id INTEGER NOT NULL,
            name TEXT NOT NULL,
            shopping REAL NOT NULL DEFAULT 0,
            cash_given REAL NOT NULL DEFAULT 0,
            FOREIGN KEY (month_id) REFERENCES months (id) ON DELETE CASCADE
          )
        ''');
        await db.execute('''
          CREATE TABLE daily_meals (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            month_id INTEGER NOT NULL,
            member_id INTEGER NOT NULL,
            day INTEGER NOT NULL,
            meals REAL NOT NULL DEFAULT 0,
            UNIQUE(month_id, member_id, day),
            FOREIGN KEY (month_id) REFERENCES months (id) ON DELETE CASCADE,
            FOREIGN KEY (member_id) REFERENCES members (id) ON DELETE CASCADE
          )
        ''');
      },
    );
    return _db!;
  }
}

class MonthHomeScreen extends StatefulWidget {
  const MonthHomeScreen({super.key});

  @override
  State<MonthHomeScreen> createState() => _MonthHomeScreenState();
}

class _MonthHomeScreenState extends State<MonthHomeScreen> {
  List<MonthRecord> _months = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadMonths();
  }

  Future<void> _loadMonths() async {
    final db = await AppDb.instance;
    final rows = await db.query('months', orderBy: 'year DESC, month DESC');
    setState(() {
      _months = rows
          .map((r) => MonthRecord(
                id: r['id'] as int,
                year: r['year'] as int,
                month: r['month'] as int,
              ))
          .toList();
      _loading = false;
    });
  }

  Future<void> _createMonthDialog() async {
    final now = DateTime.now();
    final yearCtrl = TextEditingController(text: now.year.toString());
    final monthCtrl = TextEditingController(text: now.month.toString());
    final membersCtrl = TextEditingController(text: 'Rahim, Karim, Sumi');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Month Sheet'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: yearCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Year (e.g. 2026)'),
            ),
            TextField(
              controller: monthCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Month (1-12)'),
            ),
            TextField(
              controller: membersCtrl,
              decoration: const InputDecoration(
                labelText: 'House Members (comma separated)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create')),
        ],
      ),
    );

    if (ok != true) return;
    final year = int.tryParse(yearCtrl.text.trim()) ?? now.year;
    final month = (int.tryParse(monthCtrl.text.trim()) ?? now.month).clamp(1, 12);
    final names = membersCtrl.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();

    final db = await AppDb.instance;
    await db.insert('months', {'year': year, 'month': month},
        conflictAlgorithm: ConflictAlgorithm.ignore);
    final mRows = await db.query(
      'months',
      where: 'year = ? AND month = ?',
      whereArgs: [year, month],
    );
    final monthId = mRows.first['id'] as int;

    final existingMembers = await db.query(
      'members',
      where: 'month_id = ?',
      whereArgs: [monthId],
    );
    if (existingMembers.isEmpty) {
      for (final name in names) {
        await db.insert('members', {
          'month_id': monthId,
          'name': name,
          'shopping': 0.0,
          'cash_given': 0.0,
        });
      }
    }
    await _loadMonths();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Monthly Meal Sheets')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createMonthDialog,
        icon: const Icon(Icons.add),
        label: const Text('New Month'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _months.isEmpty
              ? const Center(child: Text('Tap "+ New Month" to create a month sheet.'))
              : ListView.builder(
                  itemCount: _months.length,
                  itemBuilder: (ctx, i) {
                    final m = _months[i];
                    return ListTile(
                      leading: const Icon(Icons.table_chart),
                      title: Text('Sheet: ${m.key}'),
                      subtitle: Text('${m.daysInMonth} days'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => MonthSheetScreen(monthRecord: m),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}

class MonthSheetScreen extends StatefulWidget {
  final MonthRecord monthRecord;
  const MonthSheetScreen({super.key, required this.monthRecord});

  @override
  State<MonthSheetScreen> createState() => _MonthSheetScreenState();
}

class _MonthSheetScreenState extends State<MonthSheetScreen> {
  List<MemberRecord> _members = [];
  // meals[day][memberId] = count
  Map<int, Map<int, double>> _meals = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSheetData();
  }

  Future<void> _loadSheetData() async {
    final db = await AppDb.instance;
    final mId = widget.monthRecord.id;

    final memberRows = await db.query(
      'members',
      where: 'month_id = ?',
      whereArgs: [mId],
      orderBy: 'id ASC',
    );
    final mealRows = await db.query(
      'daily_meals',
      where: 'month_id = ?',
      whereArgs: [mId],
    );

    final members = memberRows
        .map((r) => MemberRecord(
              id: r['id'] as int,
              monthId: r['month_id'] as int,
              name: r['name'] as String,
              shopping: (r['shopping'] as num).toDouble(),
              cashGiven: (r['cash_given'] as num).toDouble(),
            ))
        .toList();

    final map = <int, Map<int, double>>{};
    for (int d = 1; d <= widget.monthRecord.daysInMonth; d++) {
      map[d] = {for (final m in members) m.id: 0.0};
    }
    for (final row in mealRows) {
      final day = row['day'] as int;
      final memId = row['member_id'] as int;
      final val = (row['meals'] as num).toDouble();
      map[day]?[memId] = val;
    }

    setState(() {
      _members = members;
      _meals = map;
      _loading = false;
    });
  }

  Future<void> _setMeal(int day, int memberId, double value) async {
    final clean = value < 0 ? 0.0 : value;
    final db = await AppDb.instance;
    await db.insert(
      'daily_meals',
      {
        'month_id': widget.monthRecord.id,
        'member_id': memberId,
        'day': day,
        'meals': clean,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    setState(() {
      _meals[day]![memberId] = clean;
    });
  }

  Future<void> _editMemberFinance(MemberRecord member) async {
    final shopCtrl = TextEditingController(text: member.shopping.toStringAsFixed(2));
    final cashCtrl = TextEditingController(text: member.cashGiven.toStringAsFixed(2));

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${member.name} — Shopping & Cash'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: shopCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Shopping Expense'),
            ),
            TextField(
              controller: cashCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Cash Given'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );

    if (saved != true) return;
    final shop = double.tryParse(shopCtrl.text.trim()) ?? member.shopping;
    final cash = double.tryParse(cashCtrl.text.trim()) ?? member.cashGiven;
    final db = await AppDb.instance;
    await db.update(
      'members',
      {'shopping': shop, 'cash_given': cash},
      where: 'id = ?',
      whereArgs: [member.id],
    );
    await _loadSheetData();
  }

  double _memberTotalMeals(int memberId) {
    double sum = 0;
    for (final dayMap in _meals.values) {
      sum += dayMap[memberId] ?? 0;
    }
    return sum;
  }

  double _dayTotalMeals(int day) {
    final dayMap = _meals[day] ?? {};
    return dayMap.values.fold(0.0, (a, b) => a + b);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final totalShopping = _members.fold(0.0, (a, m) => a + m.shopping);
    final totalMealsAll = _members.fold(0.0, (a, m) => a + _memberTotalMeals(m.id));
    final mealRate = totalMealsAll > 0 ? totalShopping / totalMealsAll : 0.0;

    return Scaffold(
      appBar: AppBar(title: Text('Sheet: ${widget.monthRecord.key}')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Text(
            'Daily Meals (Y: Date, X: Members)',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: [
                const DataColumn(label: Text('Date')),
                for (final m in _members) DataColumn(label: Text(m.name)),
                const DataColumn(label: Text('Daily Total')),
              ],
              rows: [
                for (int d = 1; d <= widget.monthRecord.daysInMonth; d++)
                  DataRow(
                    cells: [
                      DataCell(Text('${widget.monthRecord.key}-${d.toString().padLeft(2, '0')}')),
                      for (final m in _members)
                        DataCell(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.remove_circle_outline, size: 18),
                                onPressed: () =>
                                    _setMeal(d, m.id, (_meals[d]?[m.id] ?? 0) - 1),
                              ),
                              Text((_meals[d]?[m.id] ?? 0).toStringAsFixed(0)),
                              IconButton(
                                icon: const Icon(Icons.add_circle_outline, size: 18),
                                onPressed: () =>
                                    _setMeal(d, m.id, (_meals[d]?[m.id] ?? 0) + 1),
                              ),
                            ],
                          ),
                        ),
                      DataCell(Text(_dayTotalMeals(d).toStringAsFixed(1))),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Month-End Settlement (Meal Rate: ${mealRate.toStringAsFixed(2)})',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          for (final m in _members) ...[
            Builder(builder: (context) {
              final meals = _memberTotalMeals(m.id);
              final cost = meals * mealRate;
              final balance = m.totalContributed - cost;
              return Card(
                child: ListTile(
                  title: Text(m.name),
                  subtitle: Text(
                    'Meals: ${meals.toStringAsFixed(1)} | Shop: ${m.shopping.toStringAsFixed(2)} | Cash: ${m.cashGiven.toStringAsFixed(2)} | Cost: ${cost.toStringAsFixed(2)}',
                  ),
                  trailing: Text(
                    '${balance >= 0 ? '+' : ''}${balance.toStringAsFixed(2)}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: balance >= 0 ? Colors.green.shade700 : Colors.red.shade700,
                    ),
                  ),
                  onTap: () => _editMemberFinance(m),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}
