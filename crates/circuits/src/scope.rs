//! What scope(...), constellation(...), eye(...) and schematic(...) show: the JSON of
//! webui/src/engine/engine_client.ts (ScopeDescription, SchematicDescription).

use serde_json::{json, Value as Json};

use super::netlist::{evaluate_number, read_list, read_wave, Netlist, Part, PartKind, Probe, Wave, GROUND};
use super::simulation::{
    estimate_settling_time, find_common_period, find_shortest_detail, simulate_steady_period, simulate_switch_on,
};
use lunarsolve_vm::value::Value;

/// Points on the screen of a scope for one run.
const SCREEN_POINTS: usize = 2001;
const MAXIMUM_PERIOD_SAMPLES: usize = 1 << 16;

pub struct ScopeRun {
    pub step: f64,
    pub values: Vec<Vec<f64>>,
}

pub enum ScopePicture {
    Schematic(Netlist),
    Scope {
        netlist: Option<Netlist>,
        probes: Vec<Probe>,
        labels: Vec<(String, String)>,
        transient: ScopeRun,
        steady: Result<ScopeRun, String>,
        display: &'static str,
        period: Option<f64>,
        symbol_step: Option<f64>,
    },
    Note(String),
}

impl ScopePicture {
    pub fn read_value(value: &Value) -> Result<ScopePicture, String> {
        let items = read_list(value)?;
        let Some(Value::Symbol(kind)) = items.first() else {
            return Err(format!("unknown output {value}"));
        };
        match (&**kind, &items[1..]) {
            ("schematic", _) => Ok(ScopePicture::Schematic(Netlist::read_value(value)?)),
            ("scope", [circuit, duration]) => {
                let duration = match duration {
                    Value::Nothing => None,
                    duration => Some(evaluate_number(duration, "the duration")?),
                };
                build_circuit_scope(Netlist::read_value(circuit)?, duration)
            }
            ("scope-signals", [signals, rate, labels, symbol_step]) => {
                build_signal_scope(signals, rate, labels, symbol_step)
            }
            ("constellation", [sets]) => build_constellation(sets),
            ("wave", _) => build_circuit_scope(build_wave_netlist(read_wave(value)?), None),
            ("part", _) => {
                let circuit = Value::List(vec![Value::Symbol("schematic".into()), value.clone()].into());
                Ok(ScopePicture::Schematic(Netlist::read_value(&circuit)?))
            }
            ("probe", [plus, ..]) => Ok(ScopePicture::Note(format!("a scope probe on {}", format_node(plus)))),
            _ => Err(format!("unknown output {value}")),
        }
    }

    pub fn describe_as_json(&self) -> Json {
        match self {
            ScopePicture::Schematic(netlist) => netlist.describe_as_json(),
            ScopePicture::Note(text) => json!({ "kind": "text", "text": text }),
            ScopePicture::Scope { netlist, probes, labels, transient, steady, display, period, symbol_step } => {
                let schematic = netlist.as_ref().map(|netlist| {
                    let mut drawing = netlist.describe_as_json();
                    drawing["probes"] = describe_probes(netlist, probes);
                    drawing
                });
                let describe_run = |run: &ScopeRun| {
                    json!({ "start": 0.0, "step": run.step, "values": run.values.iter().map(|values| round_values(values)).collect::<Vec<_>>() })
                };
                json!({
                    "kind": "scope",
                    "schematic": schematic,
                    "channels": labels.iter().map(|(label, unit)| json!({ "label": label, "unit": unit })).collect::<Vec<_>>(),
                    "transient": describe_run(transient),
                    "steady": steady.as_ref().ok().map(describe_run),
                    "steadyNote": steady.as_ref().err(),
                    "display": display,
                    "period": period,
                    "symbolStep": symbol_step,
                })
            }
        }
    }

    pub fn describe_as_text(&self) -> String {
        match self {
            ScopePicture::Schematic(netlist) => netlist.describe_as_text(),
            ScopePicture::Note(text) => text.clone(),
            ScopePicture::Scope { labels, transient, steady, display, .. } => {
                let describe = |run: &ScopeRun, index: usize| {
                    let values = &run.values[index];
                    let low = values.iter().copied().fold(f64::INFINITY, f64::min);
                    let high = values.iter().copied().fold(f64::NEG_INFINITY, f64::max);
                    format!("{:.4} to {:.4}", low, high)
                };
                let mut lines = vec![format!("scope ({display}), in lunarsolve --web:")];
                for (index, (label, unit)) in labels.iter().enumerate() {
                    let mut line = format!("  {label}: {} {unit}", describe(transient, index));
                    if let Ok(steady) = steady {
                        line.push_str(&format!(", steady {} {unit}", describe(steady, index)));
                    }
                    lines.push(line);
                }
                lines.join("\n")
            }
        }
    }
}

fn format_node(node: &Value) -> String {
    match node {
        Value::Text(text) => text.iter().collect(),
        other => other.to_string(),
    }
}

fn describe_probes(netlist: &Netlist, probes: &[Probe]) -> Json {
    probes
        .iter()
        .enumerate()
        .map(|(channel, probe)| {
            json!({ "channel": channel, "label": probe.label, "plus": netlist.nodes[probe.plus], "minus": netlist.nodes[probe.minus] })
        })
        .collect()
}

/// Rounds to 7 significant digits, so the JSON stays short.
fn round_values(values: &[f64]) -> Vec<f64> {
    values
        .iter()
        .map(|value| if value.is_finite() { format!("{value:.6e}").parse().unwrap_or(0.0) } else { 0.0 })
        .collect()
}

/// scope(sine(5, 50)): the wave on a source, with a probe on it.
fn build_wave_netlist(wave: Wave) -> Netlist {
    Netlist {
        nodes: vec![GROUND.to_string(), "out".to_string()],
        parts: vec![Part { kind: PartKind::VoltageSource, label: "V1".to_string(), plus: 1, minus: 0, value: 0.0, wave }],
        probes: vec![Probe { label: "out".to_string(), plus: 1, minus: 0 }],
    }
}

/// The screen time: 5 periods of the sources, or 1 for samples, or until the circuit settles.
fn choose_duration(netlist: &Netlist, period: Option<f64>) -> f64 {
    let plays_samples = netlist.parts.iter().any(|part| matches!(part.wave, Wave::Samples { .. }));
    match period {
        Some(period) if plays_samples => period,
        Some(period) => 5.0 * period,
        None => estimate_settling_time(netlist),
    }
}

/// Runs a circuit: from switch-on, and in its steady state at the same times.
pub fn build_circuit_scope(netlist: Netlist, duration: Option<f64>) -> Result<ScopePicture, String> {
    let probes = netlist.list_probes();
    if probes.is_empty() {
        return Err("scope needs a probe, like probe(\"out\")".to_string());
    }
    let common_period = find_common_period(&netlist);
    let period = common_period.as_ref().ok().cloned().flatten().map(|period| period.seconds);
    let duration = duration.unwrap_or_else(|| choose_duration(&netlist, period));
    if !(duration > 0.0) {
        return Err("scope needs a duration above 0".to_string());
    }
    let step = duration / (SCREEN_POINTS - 1) as f64;
    let substeps = choose_substeps(&netlist, step);
    let transient = simulate_switch_on(&netlist, &probes, step, SCREEN_POINTS, substeps)?;
    let steady = match common_period {
        Err(note) => Err(note),
        // Only constant sources: any period shows the same flat lines.
        Ok(period) => {
            let period = period.map_or(duration, |period| period.seconds);
            build_steady_run(&netlist, &probes, period, step)
        }
    };
    let labels = probes.iter().map(|probe| (probe.label.clone(), "V".to_string())).collect();
    Ok(ScopePicture::Scope {
        netlist: Some(netlist),
        probes,
        labels,
        transient: ScopeRun { step: transient.step, values: transient.values },
        steady,
        display: "yt",
        period,
        symbol_step: None,
    })
}

/// About 100 steps for the fastest change of the sources, 4 at least per point.
pub fn choose_substeps(netlist: &Netlist, step: f64) -> usize {
    let detail = find_shortest_detail(netlist).unwrap_or(step);
    let wanted = (step / (detail / 100.0)).ceil() as usize;
    wanted.clamp(4, super::simulation::MAXIMUM_STEPS / SCREEN_POINTS)
}

fn build_steady_run(netlist: &Netlist, probes: &[Probe], period: f64, step: f64) -> Result<ScopeRun, String> {
    let detail = find_shortest_detail(netlist).unwrap_or(period).min(period);
    let wanted = ((period / detail) * 128.0).max(1024.0) as usize;
    let count = wanted.next_power_of_two().min(MAXIMUM_PERIOD_SAMPLES);
    let table = simulate_steady_period(netlist, probes, period, count)?;
    let values = table
        .iter()
        .map(|samples| {
            (0..SCREEN_POINTS)
                .map(|index| {
                    let position = (index as f64 * step / period).rem_euclid(1.0) * count as f64;
                    let low = position.floor() as usize % count;
                    let fraction = position - position.floor();
                    samples[low] * (1.0 - fraction) + samples[(low + 1) % count] * fraction
                })
                .collect()
        })
        .collect();
    Ok(ScopeRun { step, values })
}

fn read_numbers(value: &Value, what: &str) -> Result<Vec<f64>, String> {
    read_list(value)?.iter().skip(1).map(|item| evaluate_number(item, what)).collect()
}

fn build_signal_scope(signals: &Value, rate: &Value, labels: &Value, symbol_step: &Value) -> Result<ScopePicture, String> {
    let rate = evaluate_number(rate, "the rate")?;
    let values: Vec<Vec<f64>> = read_list(signals)?
        .iter()
        .skip(1)
        .map(|signal| read_numbers(signal, "scope"))
        .collect::<Result<_, _>>()?;
    let labels: Vec<String> = read_list(labels)?
        .iter()
        .skip(1)
        .map(|label| match label {
            Value::Text(text) => text.iter().collect(),
            other => other.to_string(),
        })
        .collect();
    let symbol_step = match symbol_step {
        Value::Nothing => None,
        step => Some(evaluate_number(step, "the symbol length")?),
    };
    let channel_labels = (0..values.len())
        .map(|index| (labels.get(index).cloned().unwrap_or_else(|| format!("CH{}", index + 1)), String::new()))
        .collect();
    Ok(ScopePicture::Scope {
        netlist: None,
        probes: Vec::new(),
        labels: channel_labels,
        transient: ScopeRun { step: 1.0 / rate, values },
        steady: Err("these are samples: the scope shows them as they are".to_string()),
        display: "yt",
        period: None,
        symbol_step,
    })
}

/// (constellation ([] ([] ([] re im) ...) ...)): I and Q of each list.
fn build_constellation(sets: &Value) -> Result<ScopePicture, String> {
    let mut values = Vec::new();
    let mut labels = Vec::new();
    let sets = read_list(sets)?;
    // One list is just I and Q. Two are received points over ideal ones.
    let names: &[&str] = if sets.len() == 2 { &[""] } else { &["received ", "ideal "] };
    for (index, set) in sets.iter().skip(1).enumerate() {
        let mut points: Vec<(f64, f64)> = read_list(set)?
            .iter()
            .skip(1)
            .map(|parts| {
                let numbers = read_numbers(parts, "constellation")?;
                Ok((numbers.first().copied().unwrap_or(0.0), numbers.get(1).copied().unwrap_or(0.0)))
            })
            .collect::<Result<_, String>>()?;
        if index > 0 {
            points.sort_by(|a, b| a.0.total_cmp(&b.0).then(a.1.total_cmp(&b.1)));
            points.dedup();
        }
        let name = names.get(index).copied().unwrap_or("points ");
        labels.push((format!("{name}I"), String::new()));
        labels.push((format!("{name}Q"), String::new()));
        values.push(points.iter().map(|point| point.0).collect());
        values.push(points.iter().map(|point| point.1).collect());
    }
    Ok(ScopePicture::Scope {
        netlist: None,
        probes: Vec::new(),
        labels,
        transient: ScopeRun { step: 1.0, values },
        steady: Err("a constellation has no time".to_string()),
        display: "dots",
        period: None,
        symbol_step: None,
    })
}
