// netlistsvg has no types. Only its render function is used, from built/ to skip the schema checks of its jsmodule.
declare module "netlistsvg/built/index.js" {
  /** Lays out a Yosys-style netlist with ELK and draws it with the skin. Resolves to the SVG text. */
  export function render(skin: string, netlist: object): Promise<string>;
}

/** SVG files are bundled as their text (see scripts/build.ts). */
declare module "*.svg" {
  const text: string;
  export default text;
}
