import 'package:uuid/uuid.dart';

const _uuid = Uuid();

String newId([String prefix = '']) =>
    prefix.isEmpty ? _uuid.v4() : '${prefix}_${_uuid.v4()}';

/// Stable key for generated shopping lines. Never use a display name as a
/// persistence key when a stable ingredient id exists.
String shoppingStableKey(String ingredientId, String unit) =>
    'gen:$ingredientId:$unit';
