import 'cell_presentation.dart';
import 'audit_history_screen.dart';
import 'api_health_status.dart';
import 'app_navigation_controller.dart';
import 'admin_pin_screen.dart';
import 'read_only_diagnostics.dart';
import 'hours_entry_form.dart';
import 'sheet_record_editor.dart';
import 'edit_reference_data.dart';
import 'sheet_presentation.dart';
import 'work_hours_sort.dart';
import 'operations_sort.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

const apiUrl = String.fromEnvironment('APPS_SCRIPT_URL');
const googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BudowaApp());
}

class BudowaApp extends StatefulWidget {
  const BudowaApp({super.key});
  @override
  State<BudowaApp> createState() => _BudowaAppState();
}

class _BudowaAppState extends State<BudowaApp> {
  // This State sits above the MaterialApp it creates: use its navigator key.
  final navigation = AppNavigationController();
  late final GoogleSignIn google = GoogleSignIn(
    scopes: const ['email', 'profile'],
    serverClientId: googleWebClientId.isEmpty ? null : googleWebClientId,
  );
  GoogleSignInAccount? account;
  String? token;
  String? role;
  String? apiVersion;
  String? apiDataSource;
  String? adminSession;
  String? error;
  bool busy = false;
  bool showLaunchSplash = true;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => showLaunchSplash = false);
    });
  }
  String book = 'hours';
  String tab = 'Робочі години';
  WorkHoursSort workHoursSort = WorkHoursSort.date;
  String? workHoursFilterKey;
  OperationsSort operationsSort = OperationsSort.date;
  String? operationsFilterKey;
  List<List<String>> rows = [];
  List<int> sheetRowNumbers = [];
  bool canWriteLive = false;
  SheetPresentation presentation = SheetPresentation.snapshot;
  SheetCellStyles cellStyles = SheetCellStyles();
  Map<String, bool> employeeActive = {};
  Map<String, Color> employeeColors = {};
  bool exactCellStyles = false;

  // Labels verified against the original sheets' actual header rows.
  List<String> get columnLabels {
    if (book == 'hours') {
      switch (tab) {
        case 'Робочі години':
          return const ['Дата', 'Працівник', 'Об’єкт', 'Від', 'До', 'Перерва', 'Час', 'Ставка', 'Сума', 'Аванс', 'Місяць', 'Оплата', 'Місяць', 'Залишок', 'Примітка'];
        case 'Працівники':
          return const ['Працівник', 'Посада', 'Ставка netto/год', 'Активний', 'Примітка', 'Активні працівники'];
        case 'Обʼєкти':
          return const ['Об’єкт', 'Адреса', 'Активний', 'Примітка', 'Активні об’єкти'];
        case 'Історія ставок':
          return const ['Працівник', 'Діє від', 'Ставка netto/год', 'Примітка'];
        case 'Розрахунок':
          return const ['Працівник', 'Дні', 'Години', 'Нараховано', 'Аванс', 'Виплачено', 'До виплати',
            'Дні', 'Години', 'Нараховано', 'Аванс', 'Виплачено', 'До виплати',
            'Дні', 'Години', 'Нараховано', 'Аванс', 'Виплачено', 'До виплати',
            'Дні', 'Години', 'Нараховано', 'Аванс', 'Виплачено', 'До виплати',
            'Дні', 'Години', 'Нараховано', 'Аванс', 'Виплачено', 'До виплати'];
      }
    }
    switch (tab) {
      case 'Операції':
        return const ['', 'Дата', 'Хто', 'Сума', 'Тип операції', 'Опис', 'Категорія', 'Об’єкт', 'Документ №'];
      case 'Закупівельники':
        return const ['Ім’я', 'Надходження', 'Витрати', 'Баланс'];
      case 'Довідники':
        return const ['Категорії', 'Об’єкти'];
    }
    return const [];
  }

  String columnLabel(int index) =>
      index < columnLabels.length ? columnLabels[index] : 'Колонка ${index + 1}';

  bool hasVisibleValues(List<String> record) =>
      record.any((value) => value.trim().isNotEmpty);

  String cell(List<String> row, int i) =>
      i < row.length ? row[i].trim() : '';

  bool get editableTab =>
      book == 'hours' ? <String>{
        'Робочі години', 'Працівники', 'Обʼєкти', 'Історія ставок',
      }.contains(tab)
      : <String>{'Операції', 'Закупівельники', 'Довідники'}.contains(tab);

  Future<SheetPresentation> readPresentation(String selectedBook, String selectedTab, String idToken) async {
    final firstRow = selectedTab == 'Панель' ? 3 : selectedTab == 'Розрахунок' ? 5 : 4;
    final response = await request({
      'action':'read','book':selectedBook,'tab':selectedTab,
      'start':firstRow,'limit':1,'includePresentation':true,
    },idToken);
    return SheetPresentation.fromResponse(response);
  }

  void applyMonthOptions(String selectedBook, String selectedTab, Map<int,List<String>> options, SheetPresentation palette) {
    if (selectedBook == 'hours' && selectedTab == 'Робочі години') {
      options[10] = palette.advanceMonths;
      options[12] = palette.paidMonths;
    }
  }

  Future<void> openLocalDraft() async {
    if (busy || account == null) return;
    final activeAccount = account!;
    final selectedTab = tab;
    final selectedBook = book;
    if (selectedTab != 'Операції' && selectedTab != 'Робочі години' && selectedTab != 'Історія ставок') {
      await navigation.push<void>(selectedBook == 'finance'
        ? FinanceTabDraftForm(tab: selectedTab) : HoursTabDraftForm(tab: selectedTab));
      return;
    }
    setState(() { busy = true; error = null; });
    try {
      final tokenValue = (await activeAccount.authentication).idToken;
      if (tokenValue == null) throw Exception('Не вдалося оновити авторизацію');
      final options = await loadLookupOptions(
        selectedBook, selectedTab, (payload) => request(payload, tokenValue),
      );
      final palette = await readPresentation(selectedBook, selectedTab, tokenValue);
      applyMonthOptions(selectedBook, selectedTab, options, palette);
      if (!mounted || account != activeAccount) return;
      setState(() => presentation = palette);
      await navigation.push<void>(selectedBook == 'finance'
        ? FinanceTabDraftForm(tab: selectedTab, options: options, objectColor: palette.objectColor, referenceColor: palette.financeColor)
        : selectedTab == 'Робочі години'
          ? HoursEntryForm(options: options, objectColor: palette.objectColor, employeeColor: (name)=>employeeColors[name.trim()]??Colors.white)
          : HoursTabDraftForm(tab: selectedTab, options: options));
    } catch (exception) {
      if (mounted) setState(() => error = '$exception');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> openRecordEditor([List<String>? existing]) async {
    if (!canWriteLive || !editableTab || busy) return;
    final selectedBook = book;
    final selectedTab = tab;
    if (existing != null &&
        <String>{'Закупівельники','Довідники'}.contains(selectedTab)) {
      setState(() => error =
          'Перейменування записів довідника заблоковане для захисту формул.');
      return;
    }
    final actualRow = existing == null
        ? null
        : sourceSheetRowForRecord(rows, sheetRowNumbers, existing);
    if (existing != null && actualRow == null) {
      setState(() => error = 'Не вдалося визначити рядок таблиці');
      return;
    }
    final expected = existing == null
        ? <String, String>{}
        : expectedEditableFields(testFields(selectedBook, selectedTab), existing);
    final activeAccount = account;
    if (activeAccount == null) return;
    setState(() { busy = true; error = null; });
    try {
      final tokenValue = (await activeAccount.authentication).idToken;
      if (tokenValue == null) throw Exception('Не вдалося оновити авторизацію');
      final check = ApiHealthStatus.fromResponse(
          await request({'action':'health'},tokenValue));
      if (!check.canWriteLive) {
        if (mounted) setState(() => canWriteLive = false);
        throw Exception('Сервер не дозволив Запис. Перевірте Apps Script.');
      }
      final options = retainOriginalReferences(selectedBook, selectedTab,
        await loadLookupOptions(selectedBook, selectedTab,
          (payload) => request(payload, tokenValue)), existing);
      final palette = await readPresentation(selectedBook, selectedTab, tokenValue);
      applyMonthOptions(selectedBook, selectedTab, options, palette);
      if (!mounted || account != activeAccount) return;
      setState(() => presentation = palette);
      final updated = await navigation.push<bool>(SheetRecordEditor(
          book: selectedBook,
          tab: selectedTab,
          sheetRow: actualRow,
          canWriteOpenWorkHours: check.canWriteOpenWorkHours,
          original: existing,
          options: options,
          objectColor: palette.objectColor,
          referenceColor: palette.financeColor,
          employeeColor: (name)=>employeeColors[name.trim()]??Colors.white,
          originalStyle: existing==null?null:(column)=>styleFor(existing,column),
          onSave: (values, requestId) async {
            final user = account;
            if (user == null || user != activeAccount) {
              throw Exception('Сесію змінено. Увійдіть повторно.');
            }
            final freshToken = (await user.authentication).idToken;
            if (freshToken == null) {
              throw Exception('Не вдалося оновити Google ID Token');
            }
            // Recheck the actual server permissions and source on every write.
            final liveHealth = ApiHealthStatus.fromResponse(
                await request({'action':'health'},freshToken));
            if (!liveHealth.canWriteLive) {
              if (mounted) setState(() => canWriteLive = false);
              throw Exception('Запис вимкнено на сервері.');
            }
            if (selectedBook == 'hours' && selectedTab == 'Робочі години' &&
                values['4'] == '' && !liveHealth.canWriteOpenWorkHours) {
              throw Exception('Для збереження початку без кінця оновіть робочий API.');
            }
            final payload = <String, dynamic>{
              'action': actualRow == null ? 'create' : 'update',
              'book': selectedBook,
              'tab': selectedTab,
              'values': values,
              'requestId': requestId,
              if (actualRow != null) 'rowNumber': actualRow,
              if (actualRow != null) 'expected': expected,
            };
            await request(payload, freshToken);
          },
        ),
      );
      if (updated == true && mounted) {
        await load();
        if (!mounted) return;
        navigation.showMessage(error == null
            ? 'Запис збережено та дані оновлено.'
            : 'Запис збережено. Оновлення списку не вдалося — натисніть «Оновити».');
      }
    } catch (exception) {
      if (mounted) setState(() => error = '$exception');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  SheetCellStyle styleFor(List<String> record,int column) {
    final i=rows.indexOf(record);
    return cellStyles.at(record,column) ?? fallbackCellStyle(book,tab,record,column,presentation,
      physicalRow:i>=0 && i<sheetRowNumbers.length ? sheetRowNumbers[i] : null,
      employeeActive:employeeActive);
  }

  Widget recordCell(List<String> row,int column,{String? display,bool bold=false,double size=14}) =>
    SheetCell(value:display??cell(row,column),style:styleFor(row,column),bold:bold,fontSize:size);

  Widget infoLine(List<String> record,int column,{String? label,String? display}) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      SizedBox(width: 128, child: Text(label??columnLabel(column),
        style: const TextStyle(fontSize: 13, color: Color(0xFF51647A)))),
      const SizedBox(width: 6),
      Expanded(child: recordCell(record,column,display:display)),
    ]),
  );

  Color siteColor(String name) => presentation.objectColor(name);

  Widget dataCard(List<String> record, int index, {bool showWorkDate = false}) {
    final isHours = book == 'hours';
    final isWork = isHours && tab == 'Робочі години';
    final isOperation = !isHours && tab == 'Операції';
    final isWorker = isHours && tab == 'Працівники';
    final isSite = isHours && tab == 'Обʼєкти';
    final titleColumn=isWork ? 1 : isOperation ? 5 : 0;
    final heading=cell(record,titleColumn);
    final titleStyle=styleFor(record,titleColumn);
    String displayFor(int i) {
      final value=cell(record,i);
      if ((isWork && i==0) || (isOperation && i==1) ||
          (tab=='Історія ставок' && i==1)) return displayRecordDate(value);
      if ((isOperation && i==3) ||
          (tab=='Закупівельники' && i>=1)) return displayZloty(value);
      return value;
    }
    return Card(
      color:titleStyle.background,
      surfaceTintColor:Colors.transparent,
      margin:const EdgeInsets.only(bottom:9),
      child:Padding(padding:const EdgeInsets.all(12),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          recordCell(record,titleColumn,display:heading.isEmpty?'Без назви':heading,bold:true,size:16),
          if(isWork) ...[
            infoLine(record,0,display:displayFor(0)),
            infoLine(record,2),
            if (cell(record,3).isNotEmpty && cell(record,4).isEmpty)
              const Padding(padding:EdgeInsets.only(top:4,bottom:4),
                child:Chip(avatar:Icon(Icons.schedule,size:18),
                  label:Text('Робота триває'))),
          ],
          if(isOperation) ...[
            infoLine(record,1,display:displayFor(1)),
            infoLine(record,4),
            infoLine(record,3,display:displayFor(3)),
            infoLine(record,7),
          ],
          for(var i=0;i<record.length;i++)
            if(i!=titleColumn &&
              !(isWork && (i==0 || i==2)) &&
              !(isOperation && (i==1 || i==3 || i==4 || i==7)) &&
              !(isOperation && i==0 && cell(record,i).isEmpty) &&
              !(isWorker && i==5) && !(isSite && i==4))
              infoLine(record,i,display:displayFor(i)),
          if(canWriteLive && editableTab &&
            !<String>{'Закупівельники','Довідники'}.contains(tab))
            Align(alignment:Alignment.centerRight,
              child:TextButton.icon(onPressed:busy?null:()=>openRecordEditor(record),
                icon:const Icon(Icons.edit_outlined,size:18),label:const Text('Редагувати'))),
        ])),
    );
  }

  Widget directoriesView() {
    Widget section(String title,int column) {
      final records=rows.where((r)=>cell(r,column).isNotEmpty).toList();
      return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Padding(padding:const EdgeInsets.fromLTRB(4,12,4,8),
          child:Text('$title (${records.length})',style:const TextStyle(
            fontSize:17,fontWeight:FontWeight.bold,color:Color(0xFF17365B)))),
        for(final row in records)
          Card(color:styleFor(row,column).background,surfaceTintColor:Colors.transparent,
            margin:const EdgeInsets.only(bottom:6),
            child:Padding(padding:const EdgeInsets.all(6),child:recordCell(row,column,size:15))),
      ]);
    }
    return ListView(children:[section('Категорії',0),section('Об’єкти',1)]);
  }

  Widget registryView(int statusColumn) {
    final ordered=activeFirst(rows,statusColumn);
    return ListView.builder(
      key:ValueKey('registry-$tab'),
      itemCount:ordered.length,
      itemBuilder:(context,i)=>dataCard(ordered[i],i),
    );
  }

  List<List<String>> newestFirst(List<List<String>> source, int dateColumn) {
    final indexed = source.asMap().entries.toList();
    indexed.sort((a,b) {
      final da = parseRecordDate(cell(a.value,dateColumn));
      final db = parseRecordDate(cell(b.value,dateColumn));
      if (da != null && db != null) {
        final diff = db.compareTo(da);
        if (diff != 0) return diff;
      } else if (da != null) { return -1; }
      else if (db != null) { return 1; }
      return b.key.compareTo(a.key);
    });
    return indexed.map((entry)=>entry.value).toList();
  }

  Widget operationsView() => OperationsGroupedList(
    rows: rows,
    mode: operationsSort,
    selectedKey: operationsFilterKey,
    recordBuilder: (record, index) => dataCard(record, index),
  );

  Widget rateHistoryView() {
    final ordered = newestFirst(rows, 1).where(hasVisibleValues).toList();
    return ListView.builder(
      key: const ValueKey('rates-newest-first'),
      itemCount: ordered.length,
      itemBuilder: (context, index) => dataCard(ordered[index], index),
    );
  }

  Widget workHoursView() => WorkHoursGroupedList(
    rows: rows,
    mode: workHoursSort,
    employeeActive:employeeActive,
    selectedKey: workHoursFilterKey,
    recordBuilder: (record, index) => dataCard(record, index,
      showWorkDate: workHoursSort != WorkHoursSort.date),
  );

  Widget calculationByMonthView() {
    const months=['Серпень 2026','Вересень 2026','Жовтень 2026','Листопад 2026','Грудень 2026'];
    const labels=['Дні','Години','Нараховано','Аванс','Виплачено','До виплати'];
    final ordered=rows.where((r)=>cell(r,0).isNotEmpty).toList()
      ..sort((a,b){
        final aa=employeeActive[cell(a,0)]!=false, bb=employeeActive[cell(b,0)]!=false;
        return aa!=bb ? (aa?-1:1) : compareSortNames(cell(a,0),cell(b,0));
      });
    bool hasMonth(List<String> row,int month)=>List.generate(6,(i)=>cell(row,1+month*6+i)).any((v)=>v.isNotEmpty);
    return ListView(key:const ValueKey('salary-by-month'),children:[
      for(var month=4;month>=0;month--)
        if(ordered.any((r)=>hasMonth(r,month))) ...[
          Padding(padding:const EdgeInsets.fromLTRB(4,12,4,8),
            child:Text(months[month],style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold,color:Color(0xFF17365B)))),
          for(final employee in ordered)
            if(hasMonth(employee,month))
              Card(color:styleFor(employee,0).background,surfaceTintColor:Colors.transparent,
                margin:const EdgeInsets.only(bottom:8),
                child:Padding(padding:const EdgeInsets.all(12),
                  child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    recordCell(employee,0,bold:true,size:16),
                    for(var i=0;i<6;i++) infoLine(employee,1+month*6+i,label:labels[i]),
                  ]))),
        ],
    ]);
  }

  Widget financeDashboard() {
    List<String> rowAt(int i)=>i>=0 && i<rows.length ? rows[i] : const <String>[];
    Widget metric(int i,String fallbackLabel) {
      final row=rowAt(i);
      return Card(color:Colors.white,surfaceTintColor:Colors.transparent,
        child:Padding(padding:const EdgeInsets.all(6),child:Column(
          crossAxisAlignment:CrossAxisAlignment.start,children:[
            recordCell(row,1,display:cell(row,1).isEmpty?fallbackLabel:cell(row,1),bold:true),
            const SizedBox(height:4),
            recordCell(row,2,display:displayZloty(cell(row,2)),bold:true,size:17),
          ])));
    }
    Widget dashboardCard(List<String> row,List<(String,int)> fields)=>Card(
      color:styleFor(row,1).background,surfaceTintColor:Colors.transparent,
      child:Padding(padding:const EdgeInsets.all(12),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          recordCell(row,1,bold:true,size:16),
          for(final pair in fields) infoLine(row,pair.$2,label:pair.$1,display:displayZloty(cell(row,pair.$2))),
        ])));
    return ListView(children:[
      GridView.count(crossAxisCount:2,shrinkWrap:true,
        physics:const NeverScrollableScrollPhysics(),childAspectRatio:1.65,children:[
          metric(0,'Надходження'),metric(1,'Витрати'),metric(2,'Баланс'),metric(3,'З/П працівникам'),
        ]),
      const Padding(padding:EdgeInsets.symmetric(vertical:12),
        child:Text('Баланс за об’єктами',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold))),
      for(var i=5;i<rows.length && i<=11;i++)
        if(cell(rows[i],1).isNotEmpty && cell(rows[i],1)!='Об’єкт')
          dashboardCard(rows[i],const [('З/П Загальна',2),('Витрати',3),('Надходження',4),('Баланс',5)]),
      const Padding(padding:EdgeInsets.symmetric(vertical:12),
        child:Text('Закупівельники',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold))),
      for(var i=14;i<rows.length && i<=20;i++)
        if(cell(rows[i],1).isNotEmpty && cell(rows[i],1)!='Закупівельник')
          dashboardCard(rows[i],const [('Надходження',2),('Витрати',3),('Баланс',4)]),
    ]);
  }

  Future<Map<String, dynamic>> request(Map<String, dynamic> payload, String idToken) async {
    if (apiUrl.isEmpty) throw Exception('Не задано APPS_SCRIPT_URL');
    final uri = Uri.parse(apiUrl);
    if (uri.scheme != 'https' || uri.host != 'script.google.com' ||
        !uri.path.startsWith('/macros/s/') || !uri.path.endsWith('/exec')) {
      throw Exception('Некоректна адреса Google Apps Script');
    }
    // Apps Script ContentService returns a 302 after POST. Dart does not
    // automatically follow 302 redirects for POST, so fetch the response
    // from Google's one-time content URL using GET (without the ID token).
    final client = http.Client();
    try {
      final postRequest = http.Request('POST', uri)
        ..headers['Content-Type'] = 'text/plain;charset=utf-8'
        ..body = jsonEncode({
          ...payload, 'environment': 'production', 'idToken': idToken,
          if (adminSession != null && payload['action'] != 'adminPinLogin')
            'adminSession': adminSession,
        })
        ..followRedirects = false;
      var response = await http.Response.fromStream(
        await client.send(postRequest).timeout(const Duration(seconds: 25)),
      ).timeout(const Duration(seconds: 25));

      for (var hop = 0; hop < 3 && response.statusCode == 302; hop++) {
        final location = response.headers['location'];
        if (location == null) throw Exception('HTTP 302 без Location');
        final target = uri.resolve(location);
        if (target.scheme != 'https' ||
            target.host != 'script.googleusercontent.com') {
          throw Exception('Небезпечне перенаправлення API');
        }
        final getRequest = http.Request('GET', target)
          ..followRedirects = false;
        response = await http.Response.fromStream(
          await client.send(getRequest).timeout(const Duration(seconds: 25)),
        ).timeout(const Duration(seconds: 25));
      }
      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}');
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw Exception('Некоректна відповідь API');
      }
      if (decoded['ok'] != true) {
        if (decoded['error'] == 'ADMIN_PIN_REQUIRED') {
          adminSession = null;
          if (mounted) setState(() => canWriteLive = false);
        }
        throw Exception('${decoded['error'] ?? 'API_ERROR'}');
      }
      return decoded;
    } finally {
      client.close();
    }
  }

  Future<void> login() async {
    adminSession = null;
    if (googleWebClientId.isEmpty) {
      setState(() => error = 'Не задано GOOGLE_WEB_CLIENT_ID');
      return;
    }
    setState(() { busy = true; error = null; });
    try {
      final signed = await google.signIn();
      if (signed == null) {
        if (mounted) setState(() => error = null);
        return;
      }
      final auth = await signed.authentication;
      final idToken = auth.idToken;
      if (idToken == null) throw Exception('Google не повернув ID Token. Перевірте OAuth конфігурацію.');
      var result = await request({'action': 'health'}, idToken);
      if (!mounted) return;
      var health = ApiHealthStatus.fromResponse(result);
      if (health.dataSource != 'BG Production Android API') {
        throw Exception('Не підтверджено робоче джерело. Доступ заблоковано.');
      }
      if (health.role == 'admin') {
        // A Google account alone must not grant admin access.
        if (result['adminPinRequired'] != true) {
          throw Exception('Сервер із PIN адміністраторів ще не налаштовано.');
        }
        final verified = await navigation.push<bool>(AdminPinScreen(
          adminEmail: signed.email,
          verify: (pin) async {
            final response = await request({
              'action': 'adminPinLogin', 'adminPin': pin,
            }, idToken);
            final session = response['adminSession'];
            if (response['role'] != 'admin' || session is! String ||
                !RegExp(r'^[0-9a-fA-F-]{72}$').hasMatch(session)) {
              throw const FormatException('Сервер не підтвердив сесію.');
            }
            adminSession = session;
          },
        ));
        if (verified != true) {
          await google.signOut();
          adminSession = null;
          return;
        }
        result = await request({'action': 'health'}, idToken);
        if (result['adminPinVerified'] != true) {
          throw Exception('Сервер не підтвердив пароль адміністратора.');
        }
        health = ApiHealthStatus.fromResponse(result);
        if (health.dataSource != 'BG Production Android API' || health.role != 'admin') {
          throw Exception('Робоче джерело або роль адміністратора не підтверджено.');
        }
      }
      if (!mounted) return;
      setState(() {
        account = signed;
        token = idToken;
        role = health.role;
        apiVersion = health.version;
        apiDataSource = health.dataSource;
        canWriteLive = health.canWriteLive;
      });
      await load();
    } catch (e) {
      await google.signOut();
      adminSession = null;
      if (mounted) setState(() {
        account = null; token = null; role = null;
        apiVersion = null; apiDataSource = null;
        canWriteLive = false; error = '$e';
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> load() async {
    final t = token;
    if (t == null) return;
    setState(() { busy = true; error = null; });
    try {
      final selectedBook = book;
      final selectedTab = tab;
      final currentAccount = account;
      if (currentAccount == null) return;
      final currentAuth = await currentAccount.authentication;
      final freshToken = currentAuth.idToken;
      if (freshToken == null) throw Exception('Не вдалося оновити Google ID Token. Увійдіть повторно.');
      final healthResponse = await request({'action':'health'},freshToken);
      final refreshed = ApiHealthStatus.fromResponse(healthResponse);
      if (!mounted || account != currentAccount || book != selectedBook ||
          tab != selectedTab) return;
      if (refreshed.role != role || refreshed.dataSource != 'BG Production Android API') {
        setState(() => canWriteLive = false);
        throw Exception('Права доступу змінено. Увійдіть повторно.');
      }
      setState(() {
        canWriteLive = refreshed.canWriteLive;
        apiVersion = refreshed.version;
        apiDataSource = refreshed.dataSource;
      });
      if (role == 'admin' && healthResponse['adminPinVerified'] != true) {
        adminSession = null;
        throw Exception('Сесію адміністратора завершено. Вийдіть і увійдіть із PIN.');
      }
      // Read every record, including those after fully empty page blocks.
      // v0.5 optionally tells us the last meaningful source row, reducing
      // requests without losing the original physical row numbers.
      const pageSize = 100;
      const maxPages = 100; // Explicit cap: 10 000 source rows.
      var startRow = selectedBook == 'finance' && selectedTab == 'Панель'
          ? 3 : selectedTab == 'Розрахунок' ? 5 : 4;
      final parsed = <List<String>>[];
      final rowNumbers = <int>[];
      final loadedStyles=SheetCellStyles();
      var allPagesStyled=true;
      var reachedEnd = false;
      int? lastDataRow;
      var palette = presentation;
      for (var page = 0; page < maxPages; page++) {
        if (!mounted || account != currentAccount ||
            book != selectedBook || tab != selectedTab) return;
        final result = await request({
          'action': 'read', 'book': selectedBook, 'tab': selectedTab,
          'start': startRow, 'limit': pageSize,
          if (page == 0 && apiVersion == '1.0') 'includeMeta': true,
          if (page == 0) 'includePresentation': true,
          'includeCellStyles': true,
        }, freshToken);
        if (page == 0) palette = SheetPresentation.fromResponse(result);
        if (page == 0 && result['lastDataRow'] is int) {
          lastDataRow = result['lastDataRow'] as int;
        }
        final raw = result['rows'];
        if (raw is! List || raw.any((row) => row is! List)) {
          throw const FormatException('Некоректний формат рядків API');
        }
        final portion = raw.map<List<String>>((row) =>
          (row as List).map<String>((value) =>
            value == null ? '' : '$value').toList()).toList();
        if (lastDataRow != null && lastDataRow < startRow) {
          reachedEnd = true;
          break;
        }
        if (portion.isEmpty) {
          reachedEnd = true;
          break;
        }
        if(!loadedStyles.addPage(portion,result['cellStyles'])) allPagesStyled=false;
        parsed.addAll(portion);
        for (var i = 0; i < portion.length; i++) {
          rowNumbers.add(startRow + i);
        }
        if (portion.length < pageSize ||
            (lastDataRow != null &&
                startRow + portion.length - 1 >= lastDataRow)) {
          reachedEnd = true;
          break;
        }
        startRow += portion.length;
      }
      if (!reachedEnd) {
        throw const FormatException(
          'Досягнуто межі 10000 рядків. Дані неповні — '
          'потрібне збільшення ліміту.');
      }
      final activeMap=<String,bool>{};
      final workerColors=<String,Color>{};
      if(selectedBook=='hours') {
        var workers=parsed;
        var workerStyles=loadedStyles;
        if(selectedTab!='Працівники') {
          final response=await request({'action':'read','book':'hours','tab':'Працівники',
            'start':4,'limit':50,'includeCellStyles':true},freshToken);
          final raw=response['rows'];
          if(raw is List && raw.every((r)=>r is List)) {
            workers=raw.map<List<String>>((r)=>(r as List).map<String>((v)=>v==null?'':'$v').toList()).toList();
            workerStyles=SheetCellStyles.fromPage(workers,response['cellStyles']);
          } else { workers=[]; workerStyles=SheetCellStyles(); }
        }
        for(final worker in workers) {
          final name=cell(worker,0);
          if(name.isEmpty) continue;
          activeMap[name]=cell(worker,3)=='Так';
          workerColors[name]=workerStyles.at(worker,0)?.background ??
            fallbackCellStyle('hours','Працівники',worker,0,palette).background;
        }
      }
      if (mounted && account == currentAccount && book == selectedBook && tab == selectedTab) {
        setState(() {
          token = freshToken; rows = parsed; sheetRowNumbers = rowNumbers; presentation = palette;
          cellStyles=loadedStyles; exactCellStyles=allPagesStyled;
          employeeActive=activeMap; employeeColors=workerColors;
          if (selectedBook == 'hours' && selectedTab == 'Робочі години' &&
              workHoursFilterKey != null &&
              !workHoursFilterKeys(parsed, workHoursSort).contains(workHoursFilterKey)) {
            workHoursFilterKey = null;
          }
          if (selectedBook == 'finance' && selectedTab == 'Операції' &&
              operationsFilterKey != null &&
              !operationsFilterKeys(parsed, operationsSort).contains(operationsFilterKey)) {
            operationsFilterKey = null;
          }
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> openReadOnlyDiagnostics() async {
    if (busy || account == null) return;
    final selectedAccount = account!;
    setState(() { busy = true; error = null; });
    try {
      final authorization = await selectedAccount.authentication;
      final freshToken = authorization.idToken;
      if (freshToken == null) {
        throw Exception('Не вдалося отримати Google ID Token');
      }
      if (!mounted || account != selectedAccount) return;
      await navigation.push<void>(ReadOnlyDiagnosticsScreen(
            apiVersion: apiVersion ?? 'невідома',
            dataSource: apiDataSource ?? 'не підтверджено',
            read: (tab) => request(readOnlyPayload(tab), freshToken),
          ),
      );
    } catch (exception) {
      if (mounted) {
        setState(() => error = 'Діагностику не запущено: $exception');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> openAuditHistory() async {
    final signed = account;
    if (role != 'owner' || signed == null || apiVersion != '1.0') return;
    await navigation.push<void>(AuditHistoryScreen(loadPage: (selectedBook, cursor) async {
      if (account != signed || role != 'owner') {
        throw Exception('Потрібно увійти як власник.');
      }
      final freshToken = (await signed.authentication).idToken;
      if (freshToken == null) throw Exception('Не вдалося оновити авторизацію.');
      return request({
        'action': 'history',
        'book': selectedBook,
        'tab': selectedBook == 'hours' ? 'Робочі години' : 'Операції',
        'includeDetails': true,
        if (cursor != null) 'beforeRow': cursor,
      }, freshToken);
    }));
  }

  Future<void> logout() async {
    adminSession = null;
    if (mounted) setState(() {
      account = null; token = null; role = null;
      apiVersion = null; apiDataSource = null;
      rows = []; sheetRowNumbers = []; cellStyles=SheetCellStyles(); employeeActive={}; employeeColors={}; exactCellStyles=false;
      canWriteLive = false; error = null;
      workHoursSort = WorkHoursSort.date;
      workHoursFilterKey = null;
      operationsSort = OperationsSort.date;
      operationsFilterKey = null;
    });
    await google.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final loggedIn = account != null && token != null;
    final tabs = book == 'hours'
      ? const ['Робочі години', 'Розрахунок', 'Працівники', 'Обʼєкти', 'Історія ставок']
      : const ['Операції', 'Панель', 'Закупівельники', 'Довідники'];
    return MaterialApp(
      navigatorKey: navigation.navigatorKey,
      scaffoldMessengerKey: navigation.scaffoldMessengerKey,
      debugShowCheckedModeBanner: false,
      title: 'BUDOWA GROUP',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: const Color(0xFF17365B)),
      home: showLaunchSplash
          ? const Scaffold(
              backgroundColor: Color(0xFF0756A3),
              body: SizedBox.expand(
                child: Image(
                  image: AssetImage('assets/images/splash_screen.webp'),
                  fit: BoxFit.cover,
                ),
              ),
            )
          : Scaffold(
        appBar: AppBar(title: const Text('BUDOWA GROUP'), actions: [
          if (loggedIn && role == 'owner' && apiVersion == '1.0')
            IconButton(onPressed: busy ? null : openAuditHistory,
              icon: const Icon(Icons.history), tooltip: 'Історія дій'),
          if (loggedIn) IconButton(onPressed: logout, icon: const Icon(Icons.logout), tooltip: 'Вийти')
        ]),
        body: Container(
          decoration: const BoxDecoration(
            image: DecorationImage(
              image: AssetImage('assets/images/background.webp'),
              fit: BoxFit.cover,
            ),
          ),
          child: Container(
            color: const Color(0xD9FFFFFF),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!loggedIn) ...[
                      const Text('Тестовий режим. Доступ визначає сервер після перевірки Google ID token.'),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: busy ? null : login,
                        icon: const Icon(Icons.login),
                        label: const Text('Увійти через Google'),
                      ),
                    ] else ...[
                      Text(account!.email, maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('Роль: $role', style: const TextStyle(fontSize: 12)),
                       Text(
                         "API: ${apiVersion ?? 'невідома'} • Джерело: ${apiDataSource ?? 'не підтверджено'}",
                         style: const TextStyle(fontSize: 12),
                       ),
                       Align(
                         alignment: Alignment.centerLeft,
                         child: TextButton.icon(
                           onPressed: busy ? null : openReadOnlyDiagnostics,
                           icon: const Icon(Icons.fact_check_outlined),
                           label: const Text('Перевірити всі 9 вкладок (читання)'),
                         ),
                       ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        key: ValueKey('book-$book'),
                        initialValue: book,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Розділ',
                          border: OutlineInputBorder(),
                          filled: true,
                          fillColor: Colors.white,
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(value: 'hours', child: Text('Облік робочих годин')),
                          DropdownMenuItem(value: 'finance', child: Text('Баланс і закупівлі')),
                        ],
                        onChanged: busy ? null : (v) {
                          if (v == null || v == book) return;
                          setState(() {
                            book = v;
                            tab = v == 'hours' ? 'Робочі години' : 'Операції';
                            rows = []; sheetRowNumbers = []; cellStyles=SheetCellStyles(); employeeActive={}; employeeColors={}; exactCellStyles=false;
                            workHoursFilterKey = null;
                            operationsFilterKey = null;
                          });
                          load();
                        },
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        key: ValueKey('tab-$book-$tab'),
                        initialValue: tab,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Таблиця',
                          border: OutlineInputBorder(),
                          filled: true,
                          fillColor: Colors.white,
                          isDense: true,
                        ),
                        items: tabs.map((t) =>
                          DropdownMenuItem(value: t, child: Text(t))).toList(),
                        onChanged: busy ? null : (v) {
                          if (v == null || v == tab) return;
                          setState(() {
                            tab = v; rows = []; sheetRowNumbers = []; cellStyles=SheetCellStyles(); employeeActive={}; employeeColors={}; exactCellStyles=false;
                            workHoursFilterKey = null;
                            operationsFilterKey = null;
                          });
                          load();
                        },
                      ),
                      const SizedBox(height: 8),
                      if (book == 'hours' && tab == 'Робочі години') ...[
                        WorkHoursSortSelector(
                          value: workHoursSort,
                          onChanged: busy ? null : (mode) {
                            if (mode != workHoursSort) {
                              setState(() {
                                workHoursSort = mode;
                                workHoursFilterKey = null;
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 8),
                        WorkHoursFilterSelector(
                          rows: rows,
                          mode: workHoursSort,
                          employeeActive:employeeActive,
                          choiceColor:workHoursSort==WorkHoursSort.project?siteColor:
                            workHoursSort==WorkHoursSort.worker?(name)=>employeeColors[name]??Colors.white:null,
                          selectedKey: workHoursFilterKey,
                          onChanged: busy ? null : (key) =>
                            setState(() => workHoursFilterKey = key),
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (book == 'finance' && tab == 'Операції') ...[
                        OperationsSortSelector(
                          value: operationsSort,
                          onChanged: busy ? null : (mode) {
                            if (mode != operationsSort) {
                              setState(() {
                                operationsSort = mode;
                                operationsFilterKey = null;
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 8),
                        if (operationsSort.supportsFilter) ...[
                          OperationsFilterSelector(
                            rows: rows,
                            mode: operationsSort,
                            choiceColor:(name)=>presentation.financeColor(operationsSort.column,name),
                            selectedKey: operationsFilterKey,
                            onChanged: busy ? null : (key) =>
                              setState(() => operationsFilterKey = key),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ],
                      Row(children: [
                        Expanded(child: OutlinedButton.icon(
                          onPressed: busy ? null : load,
                          icon: const Icon(Icons.refresh, size: 18),
                          label: const Text('Оновити'),
                        )),
                        if (editableTab) ...[
                          const SizedBox(width: 8),
                          Expanded(child: OutlinedButton.icon(
                            onPressed: busy ? null : canWriteLive && editableTab
                              ? () => openRecordEditor()
                              : openLocalDraft,
                            icon: Icon(canWriteLive && editableTab
                              ? Icons.add_circle_outline : Icons.edit_note, size: 18),
                            label: Text(canWriteLive && editableTab ? 'Додати' : 'Чернетка'),
                          )),
                        ],
                      ]),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Text(canWriteLive
                          ? 'РОБОЧА • Запис в оригінальні таблиці. Формули захищено.'
                          : 'РОБОЧА • Лише читання. Запис на сервері вимкнено.',
                          style: const TextStyle(color: Color(0xFF9A4500), fontSize: 12)),
                      ),
                      if (!busy && rows.isNotEmpty && !exactCellStyles)
                        const Text('Кольори: перевірена схема оригіналів; точна синхронізація клітинок очікує оновлення API.',
                          style: TextStyle(fontSize:11,color:Color(0xFF9A4500))),
                      if (busy) const LinearProgressIndicator(),
                      const SizedBox(height: 4),
                      Expanded(
                        child: rows.isEmpty
                          ? Center(child: Text(busy
                              ? 'Завантаження тестових даних…'
                              : error != null
                                ? 'Не вдалося завантажити дані'
                                : 'Немає рядків для показу'))
                          : book == 'finance' && tab == 'Панель'
                            ? financeDashboard()
                            : book == 'hours' && tab == 'Робочі години'
                            ? workHoursView()
                            : book == 'hours' && tab == 'Розрахунок'
                            ? calculationByMonthView()
                            : book == 'finance' && tab == 'Довідники'
                            ? directoriesView()
                            : book == 'finance' && tab == 'Операції'
                            ? operationsView()
                            : book == 'hours' && tab == 'Історія ставок'
                            ? rateHistoryView()
                            : book == 'hours' && tab == 'Працівники'
                            ? registryView(3)
                            : book == 'hours' && tab == 'Обʼєкти'
                            ? registryView(2)
                            : ListView.builder(
                              key: ValueKey('records-$book-$tab'),
                              itemCount: rows.length,
                              itemBuilder: (context, i) =>
                                  hasVisibleValues(rows[i])
                                      ? dataCard(rows[i], i)
                                      : const SizedBox.shrink(),
                            ),
                      ),
                    ],
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: SelectableText(error!,
                          style: const TextStyle(color: Colors.red)),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
