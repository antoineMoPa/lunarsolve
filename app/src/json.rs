//! Any lisp value as JSON, so a domain written in lisp draws its own picture data and needs no
//! Rust per picture.
//!
//!   (json-object "kind" "scope" "traces" (list floats ...))  ->  {"kind": "scope", "traces": [[...], ...]}
//!
//! Exact whole numbers stay whole, other numbers become decimals, texts and symbols strings, floats, math vectors and lists arrays.

use serde_json::{Map, Number, Value as Json};

use lunarsolve_vm::value::Value;

pub fn convert_value_to_json(value: &Value) -> Result<Json, String> {
    Ok(match value {
        Value::Nothing => Json::Null,
        Value::Boolean(boolean) => Json::Bool(*boolean),
        Value::Number(number) => match number.to_small_integer() {
            Some(whole) if number.get_approximate_digits() == 0 => Json::from(whole),
            _ => convert_float_to_json(number.to_float()),
        },
        Value::Symbol(name) => Json::String(name.to_string()),
        Value::Text(characters) => Json::String(characters.iter().collect()),
        Value::Floats(numbers) => Json::Array(numbers.iter().map(|n| convert_float_to_json(*n)).collect()),
        Value::List(list) => {
            let items = list.copy_to_vec();
            match &items[..] {
                [Value::Symbol(head), pairs @ ..] if &**head == "json-object" => convert_pairs_to_object(pairs)?,
                [Value::Symbol(head), rest @ ..] if &**head == "[]" => convert_items_to_array(rest)?,
                all => convert_items_to_array(all)?,
            }
        }
        Value::Native(_) | Value::Function(_) => return Err(format!("cannot turn {value} into picture data")),
    })
}

/// NaN and infinities become null: JSON has no such numbers.
fn convert_float_to_json(number: f64) -> Json {
    Number::from_f64(number).map_or(Json::Null, Json::Number)
}

fn convert_items_to_array(items: &[Value]) -> Result<Json, String> {
    Ok(Json::Array(items.iter().map(convert_value_to_json).collect::<Result<_, _>>()?))
}

fn convert_pairs_to_object(pairs: &[Value]) -> Result<Json, String> {
    if pairs.len() % 2 != 0 {
        return Err("json-object expects keys and values in pairs".to_string());
    }
    let mut object = Map::new();
    for pair in pairs.chunks(2) {
        let key = match &pair[0] {
            Value::Text(characters) => characters.iter().collect(),
            Value::Symbol(name) => name.to_string(),
            other => return Err(format!("json-object keys are texts, got {other}")),
        };
        object.insert(key, convert_value_to_json(&pair[1])?);
    }
    Ok(Json::Object(object))
}
