use std::fmt;
use std::iter;
use std::rc::Rc;

use crate::value::Value;

/// An immutable linked list. Taking the rest, prepending and counting never copy items,
/// so lisp code can walk and build long lists cheaply.
#[derive(Clone, Default)]
pub struct List(Option<Rc<Node>>);

struct Node {
    first: Value,
    rest: List,
    count: usize,
}

impl List {
    pub fn get_first(&self) -> Option<&Value> {
        self.0.as_ref().map(|node| &node.first)
    }

    pub fn get_rest(&self) -> Option<&List> {
        self.0.as_ref().map(|node| &node.rest)
    }

    pub fn count_items(&self) -> usize {
        self.0.as_ref().map_or(0, |node| node.count)
    }

    pub fn prepend_item(&self, first: Value) -> List {
        let count = self.count_items() + 1;
        List(Some(Rc::new(Node {
            first,
            rest: self.clone(),
            count,
        })))
    }

    pub fn iterate_items(&self) -> impl Iterator<Item = &Value> {
        iter::successors(self.0.as_deref(), |node| node.rest.0.as_deref()).map(|node| &node.first)
    }

    /// Copies the items, for Rust code that matches on slices.
    pub fn copy_to_vec(&self) -> Vec<Value> {
        self.iterate_items().cloned().collect()
    }
}

impl From<Vec<Value>> for List {
    fn from(items: Vec<Value>) -> Self {
        items
            .into_iter()
            .rev()
            .fold(List::default(), |rest, item| rest.prepend_item(item))
    }
}

impl PartialEq for List {
    fn eq(&self, other: &Self) -> bool {
        self.count_items() == other.count_items() && self.iterate_items().eq(other.iterate_items())
    }
}

impl fmt::Debug for List {
    fn fmt(&self, f: &mut fmt::Formatter) -> fmt::Result {
        f.debug_list().entries(self.iterate_items()).finish()
    }
}

/// Frees nodes with a loop. Rust's default recursion overflows the stack on long or deep lists.
impl Drop for List {
    fn drop(&mut self) {
        let mut pending = Vec::new();
        let mut current = self.0.take();
        while let Some(shared_node) = current {
            // Another list still uses the node if this fails.
            if let Ok(mut node) = Rc::try_unwrap(shared_node) {
                pending.extend(node.rest.0.take());
                if let Value::List(inner) = &mut node.first {
                    pending.extend(inner.0.take());
                }
            }
            current = pending.pop();
        }
    }
}
