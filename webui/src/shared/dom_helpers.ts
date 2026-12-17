type Child = Node | string | null | undefined;

export function createElement<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  attributes: Record<string, string> = {},
  ...children: Child[]
): HTMLElementTagNameMap[K] {
  const element = document.createElement(tag);
  for (const [name, value] of Object.entries(attributes)) element.setAttribute(name, value);
  for (const child of children) if (child !== null && child !== undefined) element.append(child);
  return element;
}

export function createButton(label: string, className: string, action: () => void, title?: string): HTMLButtonElement {
  const attributes: Record<string, string> = { class: className, type: "button" };
  if (title) Object.assign(attributes, { title, "aria-label": title });
  const button = createElement("button", attributes, label);
  button.addEventListener("click", action);
  return button;
}
