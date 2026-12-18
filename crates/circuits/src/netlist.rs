//! Reads a circuit of lib/circuits.lisp into numbers: parts between nodes, probes and waves.
//!
//!   (schematic (part kind plus minus value) ... (probe plus minus label) ...)

use std::rc::Rc;

use serde_json::{json, Value as Json};

use lunarsolve_kernels::numeric::NumericFunction;
use lunarsolve_vm::rational::Rational;
use lunarsolve_vm::value::Value;

pub const GROUND: &str = "gnd";
pub const MAXIMUM_NODES: usize = 60;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PartKind {
    Resistor,
    Capacitor,
    Inductor,
    VoltageSource,
    CurrentSource,
}

impl PartKind {
    fn read_name(name: &str) -> Option<PartKind> {
        Some(match name {
            "resistor" => PartKind::Resistor,
            "capacitor" => PartKind::Capacitor,
            "inductor" => PartKind::Inductor,
            "voltage_source" => PartKind::VoltageSource,
            "current_source" => PartKind::CurrentSource,
            _ => return None,
        })
    }

    pub fn get_name(self) -> &'static str {
        match self {
            PartKind::Resistor => "resistor",
            PartKind::Capacitor => "capacitor",
            PartKind::Inductor => "inductor",
            PartKind::VoltageSource => "voltage_source",
            PartKind::CurrentSource => "current_source",
        }
    }

    fn get_label_letter(self) -> &'static str {
        match self {
            PartKind::Resistor => "R",
            PartKind::Capacitor => "C",
            PartKind::Inductor => "L",
            PartKind::VoltageSource => "V",
            PartKind::CurrentSource => "I",
        }
    }

    fn get_unit(self) -> &'static str {
        match self {
            PartKind::Resistor => "Ω",
            PartKind::Capacitor => "F",
            PartKind::Inductor => "H",
            PartKind::VoltageSource => "V",
            PartKind::CurrentSource => "A",
        }
    }

    pub fn is_source(self) -> bool {
        matches!(self, PartKind::VoltageSource | PartKind::CurrentSource)
    }
}

/// What a source gives over time.
#[derive(Debug, Clone)]
pub enum Wave {
    Constant(f64),
    Sine { amplitude: f64, frequency: Frequency, phase: f64 },
    Square { amplitude: f64, frequency: Frequency, duty: f64 },
    Triangle { amplitude: f64, frequency: Frequency },
    /// Plays the samples at `rate`, then starts over. Linear between samples.
    Samples { rate: Frequency, samples: Rc<Vec<f64>> },
    /// A formula of t, with no period.
    Formula(Rc<Value>),
}

/// A frequency in Hz, exact when the program gave a number, so periods add up exactly.
#[derive(Debug, Clone, PartialEq)]
pub struct Frequency {
    pub exact: Option<Rational>,
    pub hertz: f64,
}

impl Wave {
    pub fn read_value_at(&self, time: f64, formula: &mut Option<NumericFunction>) -> f64 {
        use std::f64::consts::TAU;
        match self {
            Wave::Constant(value) => *value,
            Wave::Sine { amplitude, frequency, phase } => amplitude * (TAU * frequency.hertz * time + phase).sin(),
            Wave::Square { amplitude, frequency, duty } => {
                let position = (time * frequency.hertz).rem_euclid(1.0);
                if position < *duty { *amplitude } else { 0.0 }
            }
            Wave::Triangle { amplitude, frequency } => {
                let position = (time * frequency.hertz + 0.25).rem_euclid(1.0);
                amplitude * (if position < 0.5 { 4.0 * position - 1.0 } else { 3.0 - 4.0 * position })
            }
            Wave::Samples { rate, samples } => {
                let position = (time * rate.hertz).rem_euclid(samples.len() as f64);
                let index = position.floor() as usize % samples.len();
                let next = (index + 1) % samples.len();
                let fraction = position - position.floor();
                samples[index] * (1.0 - fraction) + samples[next] * fraction
            }
            Wave::Formula(_) => match formula {
                Some(function) => {
                    function.set_time(time);
                    function.evaluate_at(&[])
                }
                None => 0.0,
            },
        }
    }

    /// The repeat time, exact when it can be. None for a constant or a formula.
    pub fn find_period(&self) -> Option<Period> {
        let invert = |frequency: &Frequency| Period {
            exact: frequency.exact.as_ref().and_then(|hertz| Rational::ONE.divide_number(hertz).ok()),
            seconds: 1.0 / frequency.hertz,
        };
        match self {
            Wave::Sine { frequency, .. } | Wave::Square { frequency, .. } | Wave::Triangle { frequency, .. } => {
                Some(invert(frequency))
            }
            Wave::Samples { rate, samples } => {
                let count = Rational::from_count(samples.len());
                Some(Period {
                    exact: rate.exact.as_ref().and_then(|hertz| count.divide_number(hertz).ok()),
                    seconds: samples.len() as f64 / rate.hertz,
                })
            }
            Wave::Constant(_) | Wave::Formula(_) => None,
        }
    }

    pub fn is_formula(&self) -> bool {
        matches!(self, Wave::Formula(_))
    }

    pub fn compile_formula(&self) -> Result<Option<NumericFunction>, String> {
        let Wave::Formula(formula) = self else { return Ok(None) };
        let no_names: [Rc<str>; 0] = [];
        NumericFunction::compile_formula(formula, &no_names)
            .map(Some)
            .map_err(|_| format!("a source cannot compute {formula}: only t may be unknown"))
    }

    /// "sine 5 V 50 Hz", for the schematic.
    pub fn describe(&self, unit: &str) -> String {
        match self {
            Wave::Constant(value) => format_engineering(*value, unit),
            Wave::Sine { amplitude, frequency, .. } => {
                format!("sine {} {}", format_engineering(*amplitude, unit), format_engineering(frequency.hertz, "Hz"))
            }
            Wave::Square { amplitude, frequency, .. } => {
                format!("square {} {}", format_engineering(*amplitude, unit), format_engineering(frequency.hertz, "Hz"))
            }
            Wave::Triangle { amplitude, frequency } => {
                format!("triangle {} {}", format_engineering(*amplitude, unit), format_engineering(frequency.hertz, "Hz"))
            }
            Wave::Samples { rate, samples } => {
                format!("{} samples at {}", samples.len(), format_engineering(rate.hertz, "Hz"))
            }
            Wave::Formula(formula) => format!("{formula} {unit}"),
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct Period {
    pub exact: Option<Rational>,
    pub seconds: f64,
}

#[derive(Debug, Clone)]
pub struct Part {
    pub kind: PartKind,
    pub label: String,
    /// Node indexes: 0 is the ground.
    pub plus: usize,
    pub minus: usize,
    /// Ohms, farads or henries. Unused by sources.
    pub value: f64,
    pub wave: Wave,
}

#[derive(Debug, Clone)]
pub struct Probe {
    pub label: String,
    pub plus: usize,
    pub minus: usize,
}

#[derive(Debug, Clone)]
pub struct Netlist {
    /// The names of the nodes, the ground first.
    pub nodes: Vec<String>,
    pub parts: Vec<Part>,
    pub probes: Vec<Probe>,
}

impl Netlist {
    pub fn read_value(value: &Value) -> Result<Netlist, String> {
        let items = read_list(value)?;
        let mut netlist = Netlist { nodes: vec![GROUND.to_string()], parts: Vec::new(), probes: Vec::new() };
        let mut label_counts = [0usize; 5];
        for item in items.iter().skip(1) {
            let fields = read_list(item)?;
            match &fields[..] {
                [Value::Symbol(head), Value::Symbol(kind), plus, minus, amount] if &**head == "part" => {
                    let kind = PartKind::read_name(kind).ok_or_else(|| format!("unknown part {kind}"))?;
                    let count = &mut label_counts[kind as usize];
                    *count += 1;
                    let label = format!("{}{count}", kind.get_label_letter());
                    let plus = netlist.find_node(plus)?;
                    let minus = netlist.find_node(minus)?;
                    let (value, wave) = if kind.is_source() {
                        (0.0, read_wave(amount)?)
                    } else {
                        let value = evaluate_number(amount, &label)?;
                        if !(value > 0.0) {
                            return Err(format!("{label} needs a value above 0, got {amount}"));
                        }
                        (value, Wave::Constant(0.0))
                    };
                    netlist.parts.push(Part { kind, label, plus, minus, value, wave });
                }
                [Value::Symbol(head), plus, minus, Value::Text(label)] if &**head == "probe" => {
                    let plus = netlist.find_node(plus)?;
                    let minus = netlist.find_node(minus)?;
                    netlist.probes.push(Probe { label: label.iter().collect(), plus, minus });
                }
                _ => return Err(format!("unknown part of a circuit {item}")),
            }
        }
        if netlist.nodes.len() > MAXIMUM_NODES {
            return Err(format!("a circuit has up to {MAXIMUM_NODES} nodes"));
        }
        for probe in &netlist.probes {
            if !netlist.parts.iter().any(|part| [part.plus, part.minus].iter().any(|node| *node == probe.plus)) {
                return Err(format!("probe {}: no part touches the node {}", probe.label, netlist.nodes[probe.plus]));
            }
        }
        Ok(netlist)
    }

    fn find_node(&mut self, name: &Value) -> Result<usize, String> {
        let Value::Text(name) = name else {
            return Err(format!("a node is a text like \"in\", got {name}"));
        };
        let name: String = name.iter().collect();
        if let Some(index) = self.nodes.iter().position(|known| *known == name) {
            return Ok(index);
        }
        self.nodes.push(name);
        Ok(self.nodes.len() - 1)
    }

    /// The probes, or every named node when there are none (up to 4).
    pub fn list_probes(&self) -> Vec<Probe> {
        if !self.probes.is_empty() {
            return self.probes.iter().take(4).cloned().collect();
        }
        (1..self.nodes.len())
            .take(4)
            .map(|node| Probe { label: self.nodes[node].clone(), plus: node, minus: 0 })
            .collect()
    }

    /// What webui/src/circuits/schematic_view.ts reads.
    pub fn describe_as_json(&self) -> Json {
        let parts: Vec<Json> = self
            .parts
            .iter()
            .map(|part| {
                let value = if part.kind.is_source() {
                    part.wave.describe(part.kind.get_unit())
                } else {
                    format_engineering(part.value, part.kind.get_unit())
                };
                json!({
                    "kind": part.kind.get_name(), "label": part.label, "value": value,
                    "nodes": [self.nodes[part.plus], self.nodes[part.minus]],
                })
            })
            .collect();
        let probes: Vec<Json> = self
            .probes
            .iter()
            .take(4)
            .enumerate()
            .map(|(channel, probe)| {
                json!({
                    "channel": channel, "label": probe.label,
                    "plus": self.nodes[probe.plus], "minus": self.nodes[probe.minus],
                })
            })
            .collect();
        json!({ "kind": "schematic", "parts": parts, "probes": probes })
    }

    pub fn describe_as_text(&self) -> String {
        let parts: Vec<String> = self
            .parts
            .iter()
            .map(|part| {
                let value = if part.kind.is_source() {
                    part.wave.describe(part.kind.get_unit())
                } else {
                    format_engineering(part.value, part.kind.get_unit())
                };
                format!("{} {} {}-{}", part.label, value, self.nodes[part.plus], self.nodes[part.minus])
            })
            .collect();
        format!("circuit: {}", parts.join(", "))
    }
}

/// (wave sine amplitude frequency phase), a number, or (wave formula f).
pub fn read_wave(value: &Value) -> Result<Wave, String> {
    if let Value::Number(number) = value {
        return Ok(Wave::Constant(number.to_float()));
    }
    let fields = read_list(value)?;
    let what = "a source";
    match &fields[..] {
        [Value::Symbol(head), Value::Symbol(kind), rest @ ..] if &**head == "wave" => match (&**kind, rest) {
            ("sine", [amplitude, frequency, phase]) => Ok(Wave::Sine {
                amplitude: evaluate_number(amplitude, what)?,
                frequency: read_frequency(frequency)?,
                phase: evaluate_number(phase, what)?,
            }),
            ("square", [amplitude, frequency, duty]) => Ok(Wave::Square {
                amplitude: evaluate_number(amplitude, what)?,
                frequency: read_frequency(frequency)?,
                duty: evaluate_number(duty, what)?,
            }),
            ("triangle", [amplitude, frequency]) => Ok(Wave::Triangle {
                amplitude: evaluate_number(amplitude, what)?,
                frequency: read_frequency(frequency)?,
            }),
            ("samples", [rate, samples]) => {
                let samples: Vec<f64> = read_list(samples)?
                    .iter()
                    .skip(1)
                    .map(|sample| evaluate_number(sample, "samples"))
                    .collect::<Result<_, _>>()?;
                if samples.is_empty() {
                    return Err("samples needs numbers".to_string());
                }
                Ok(Wave::Samples { rate: read_frequency(rate)?, samples: Rc::new(samples) })
            }
            ("formula", [formula]) => Ok(Wave::Formula(Rc::new(formula.clone()))),
            _ => Err(format!("unknown wave {value}")),
        },
        _ => Ok(Wave::Constant(evaluate_number(value, what)?)),
    }
}

fn read_frequency(value: &Value) -> Result<Frequency, String> {
    let hertz = evaluate_number(value, "a frequency")?;
    if !(hertz > 0.0) {
        return Err(format!("a frequency is above 0, got {value}"));
    }
    let exact = match value {
        Value::Number(number) if number.get_approximate_digits() == 0 => Some(number.clone()),
        _ => None,
    };
    Ok(Frequency { exact, hertz })
}

/// A number, or a formula of numbers like 1/(2*π*sqrt(10)).
pub fn evaluate_number(value: &Value, what: &str) -> Result<f64, String> {
    if let Value::Number(number) = value {
        return Ok(number.to_float());
    }
    let no_names: [Rc<str>; 0] = [];
    let number = NumericFunction::compile_formula(value, &no_names)
        .map_err(|_| format!("{what} needs a number, got {value}"))?
        .evaluate_at(&[]);
    if number.is_finite() { Ok(number) } else { Err(format!("{what} needs a number, got {value}")) }
}

pub fn read_list(value: &Value) -> Result<Vec<Value>, String> {
    match value {
        Value::List(items) => Ok(items.copy_to_vec()),
        _ => Err(format!("expected a list, got {value}")),
    }
}

/// 1500, "Ω" -> "1.5 kΩ". 2.2e-6, "F" -> "2.2 µF".
pub fn format_engineering(value: f64, unit: &str) -> String {
    if value == 0.0 || !value.is_finite() {
        return format!("{value} {unit}").trim_end().to_string();
    }
    const PREFIXES: [(f64, &str); 9] = [
        (1e9, "G"), (1e6, "M"), (1e3, "k"), (1.0, ""), (1e-3, "m"), (1e-6, "µ"), (1e-9, "n"), (1e-12, "p"), (1e-15, "f"),
    ];
    let size = value.abs();
    let (scale, prefix) = PREFIXES
        .iter()
        .find(|(scale, _)| size >= scale * 0.999_999)
        .copied()
        .unwrap_or((1e-15, "f"));
    let scaled = value / scale;
    let text = format!("{:.3}", scaled);
    let text = text.trim_end_matches('0').trim_end_matches('.');
    format!("{text} {prefix}{unit}").trim_end().to_string()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn formats_values_with_engineering_prefixes() {
        assert_eq!(format_engineering(1500.0, "Ω"), "1.5 kΩ");
        assert_eq!(format_engineering(2.2e-6, "F"), "2.2 µF");
        assert_eq!(format_engineering(0.01, "H"), "10 mH");
        assert_eq!(format_engineering(5.0, "V"), "5 V");
        assert_eq!(format_engineering(-3.0, "V"), "-3 V");
    }
}
