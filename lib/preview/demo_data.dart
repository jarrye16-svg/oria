import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../core/formatters.dart';
import '../core/preview_config.dart';
import '../models/house.dart';

const demoHouse =
    House(id: 'casa-exemplo', name: 'Família Aurora', role: 'admin');
const personalDemoHouse =
    House(id: 'espaco-pessoal-exemplo', name: 'Minhas finanças', role: 'admin');
const travelDemoHouse = House(
    id: 'espaco-viagem-exemplo', name: 'Viagem em família', role: 'member');
const demoHouses = [demoHouse, personalDemoHouse, travelDemoHouse];

const user = '7729a2c3-1067-4716-9978-f70935aca0f4';
const email = 'conta@example.com';
final today = DateTime.now();
final month = DateTime(today.year, today.month);

Map<String, dynamic> entry(String id, DateTime period, String title, num amount,
        String type, String status, String group, int day,
        {String? card, bool recurring = false, House house = demoHouse}) =>
    {
      'id': id,
      'house_id': house.id,
      'title': title,
      'amount': amount,
      'type': type,
      'status': status,
      'group_id': group,
      'competence_month': isoDate(period),
      'due_date': isoDate(DateTime(period.year, period.month, day)),
      'mode': card != null
          ? 'card_invoice'
          : type == 'income'
              ? 'income'
              : 'fixed_expense',
      'card_id': card,
      'is_recurring': recurring,
      'responsible': card == 'inter' ? 'Rafa' : 'Marina',
    };

final entries = [
  entry('01', month, 'Salário Marina', 5400, 'income', 'paid', 'renda', 5,
      recurring: true),
  entry('02', month, 'Salário Rafa', 3950, 'income', 'paid', 'renda', 7,
      recurring: true),
  entry('03', month, 'Aluguel', 1950, 'expense', 'paid', 'casa', 6,
      recurring: true),
  entry('04', month, 'Mercado', 680.30, 'expense', 'paid', 'mercado', 8),
  entry('05', month, 'Conta de luz', 188.40, 'expense', 'pending', 'casa', 18,
      recurring: true),
  entry('06', month, 'Internet', 119.90, 'expense', 'pending', 'casa', 20,
      recurring: true),
  entry('07', month, 'Academia', 129.90, 'expense', 'paid', 'saude', 10,
      recurring: true),
  entry('08', month, 'Fatura Roxinho', 1258.80, 'expense', 'pending', 'cartoes',
      21,
      card: 'nubank'),
  entry('09', month, 'Fatura Laranjinha', 842.90, 'expense', 'paid', 'cartoes',
      12,
      card: 'inter'),
  entry(
      '10', month, 'Combustível', 312.50, 'expense', 'paid', 'transporte', 11),
  entry('p01', month, 'Trabalho autônomo', 2870, 'income', 'paid', 'renda', 8,
      house: personalDemoHouse),
  entry(
      'p02', month, 'Curso de fotografia', 210, 'expense', 'paid', 'saude', 12,
      house: personalDemoHouse),
  entry('v01', month, 'Hospedagem da viagem', 980, 'expense', 'pending', 'casa',
      16,
      house: travelDemoHouse),
  for (var index = 1; index <= 5; index++) ...[
    entry('i$index', DateTime(month.year, month.month - index), 'Renda da casa',
        9260 - index * 85, 'income', 'paid', 'renda', 6),
    entry('h$index', DateTime(month.year, month.month - index), 'Moradia',
        1900 + index * 22, 'expense', 'paid', 'casa', 8),
    entry('m$index', DateTime(month.year, month.month - index), 'Mercado',
        840 - index * 36, 'expense', 'paid', 'mercado', 12),
    entry('t$index', DateTime(month.year, month.month - index), 'Transporte',
        330 + index * 74, 'expense', 'paid', 'transporte', 15),
    entry('c$index', DateTime(month.year, month.month - index), 'Cartões',
        2145 - index * 115, 'expense', 'paid', 'cartoes', 19),
  ],
];

List<Map<String, dynamic>> groups(House house) => [
      for (final (id, name, kind, color) in [
        ('renda', 'Renda', 'income', '#15803D'),
        ('casa', 'Moradia', 'expense', '#2453D4'),
        ('mercado', 'Mercado', 'expense', '#7C3AED'),
        ('cartoes', 'Cartões', 'expense', '#0E7490'),
        ('saude', 'Saúde', 'expense', '#BE185D'),
        ('transporte', 'Transporte', 'expense', '#B45309'),
      ])
        {
          'id': id,
          'house_id': house.id,
          'name': name,
          'kind': kind,
          'color': color,
        }
    ];

List<Map<String, dynamic>> cards(House house) => house == demoHouse
    ? [
        for (final (id, bank, owner, close, due, limit) in [
          ('nubank', 'Nubank', 'Marina', 11, 21, 6000),
          ('inter', 'Inter', 'Rafa', 3, 12, 4800),
        ])
          {
            'id': id,
            'house_id': house.id,
            'name': id == 'nubank' ? 'Roxinho' : 'Laranjinha',
            'bank_name': bank,
            'owner_name': owner,
            'closing_day': close,
            'due_day': due,
            'limit_amount': limit,
            'is_active': true,
          }
      ]
    : [];

List<Map<String, dynamic>> goals(House house) => house == demoHouse
    ? [
        for (final (id, title, target, saved) in [
          ('reserva', 'Reserva de emergência', 12000, 6850),
          ('viagem', 'Viagem em família', 4800, 2760),
          ('casa', 'Reforma da cozinha', 2500, 2500),
        ])
          {
            'id': id,
            'house_id': house.id,
            'name': title,
            'owner_name': 'Casa',
            'target_date': isoDate(DateTime(month.year, month.month + 8, 1)),
            'target_amount': target,
            'current_amount': saved,
            'is_active': true,
          }
      ]
    : [];

List<Map<String, dynamic>> selectEntries(Uri uri, House house) {
  final query = uri.queryParametersAll;
  if ((query['offset']?.firstOrNull ?? '0') != '0') return [];
  if (query.containsKey('goal_id')) return [];
  return entries.where((record) {
    if (record['house_id'] != house.id) return false;
    for (final field in ['competence_month', 'type', 'card_id', 'mode']) {
      for (final filter in query[field] ?? <String>[]) {
        final value = '${record[field]}';
        final predicate = filter.split('.').first;
        final comparison =
            value.compareTo(filter.substring(predicate.length + 1));
        if (predicate == 'eq' && comparison != 0) return false;
        if (predicate == 'gte' && comparison < 0) return false;
        if (predicate == 'lt' && comparison >= 0) return false;
      }
    }
    if (query.containsKey('or') && record['status'] != 'pending') return false;
    return true;
  }).toList();
}

String tokenPart(Object value) =>
    base64UrlEncode(utf8.encode(jsonEncode(value))).replaceAll('=', '');

Object? fixture(http.Request request) {
  final name = request.url.pathSegments.last;
  if (name == 'token') {
    final expiration =
        today.add(const Duration(days: 7)).millisecondsSinceEpoch ~/ 1000;
    final jwt = [
      tokenPart({'alg': 'HS256', 'typ': 'JWT'}),
      tokenPart({'exp': expiration, 'sub': user, 'role': 'authenticated'}),
      'signature-for-local-captures',
    ].join('.');
    return {
      'access_token': jwt,
      'token_type': 'bearer',
      'expires_in': 604800,
      'refresh_token': 'local-capture-only',
      'user': {
        'id': user,
        'aud': 'authenticated',
        'role': 'authenticated',
        'email': email,
        'created_at': today.toUtc().toIso8601String(),
        'app_metadata': <String, dynamic>{},
        'user_metadata': {'full_name': 'Marina'},
      },
    };
  }
  final houseFilter = request.url.queryParameters['house_id'];
  final house =
      demoHouses.where((house) => houseFilter == 'eq.${house.id}').firstOrNull;
  switch (name) {
    case 'entries':
      return house == null ? [] : selectEntries(request.url, house);
    case 'entry_groups':
      return house == null ? [] : groups(house);
    case 'financial_cards':
      return house == null ? [] : cards(house);
    case 'goals':
      return house == null ? [] : goals(house);
    case 'goal_movements':
      if ((request.url.queryParameters['offset'] ?? '0') != '0' ||
          !{'eq.reserva', 'eq.viagem', 'eq.casa'}
              .contains(request.url.queryParameters['goal_id'])) return [];
      return [
        {
          'id': 'ag01',
          'amount': 350,
          'kind': 'deposit',
          'note': 'Reserva do mês',
          'created_at': today.toUtc().toIso8601String()
        },
      ];
    case 'get_house_access':
      final parameters = jsonDecode(request.body) as Map<String, dynamic>;
      final spaceId = parameters['p_house_id'];
      final known = demoHouses.any((space) => space.id == spaceId);
      return {
        'house_id': spaceId,
        'status': known ? 'ativa' : 'cancelada',
        'can_read': known,
        'can_write': false,
        'trial_days_remaining': 0,
      };
    case 'get_my_houses':
      return [
        for (final space in demoHouses)
          {'house_id': space.id, 'house_name': space.name, 'role': space.role},
      ];
    case 'get_push_device_state':
      return false;
    case 'house_shared_report_months':
      return null;
    default:
      return <Object>[];
  }
}

final demoClient = MockClient((request) async {
  if (request.url.origin != previewMockUrl) {
    throw StateError('Destino indisponível na demonstração.');
  }
  final path = request.url.path;
  final allowed = request.method == 'GET' ||
      (request.method == 'POST' &&
          (path.endsWith('/token') ||
              path.endsWith('/get_house_access') ||
              path.endsWith('/get_my_houses')));
  return http.Response(
    jsonEncode(allowed
        ? fixture(request)
        : {
            'message':
                'Este ambiente de demonstração usa dados somente para consulta.'
          }),
    allowed ? 200 : 403,
    headers: {'content-type': 'application/json'},
    request: request,
  );
});
