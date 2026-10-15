// Draws a guide's diagrams the way its page does, without a browser.
//
// The guides in docs/ draw their timelines and scene pictures with a script
// that finds each <figure> and puts an <svg> into it. build_docs.py hands
// this the script and, for each selector it queries, the figures it would
// find - their attributes, and the data-d of the card around them - and this
// runs the script against stand-ins for those figures and prints the SVG each
// one was given:
//
//   node docs_diagrams.js < {"script": "...", "figures": {"figure.tl[data-tl]": [...]}}
//   -> {"figure.tl[data-tl]": ["<svg ...>", null, ...]}
//
// The scripts only find figures, read an attribute, and set the figure's
// content, so that is all the stand-ins can do.
'use strict';

let input = '';
process.stdin.on('data', (d) => (input += d));
process.stdin.on('end', () => {
  const { script, figures } = JSON.parse(input);
  const drawn = {};
  const document = {
    querySelectorAll(selector) {
      const found = figures[selector] || [];
      drawn[selector] = found.map(() => null);
      return found.map((fig, i) => ({
        getAttribute: (name) =>
          Object.prototype.hasOwnProperty.call(fig.attrs, name)
            ? fig.attrs[name]
            : null,
        querySelector: (s) => (s === 'figcaption' && fig.caption ? {} : null),
        closest: (s) =>
          s === '[data-d]' && fig.host != null
            ? { getAttribute: (n) => (n === 'data-d' ? fig.host : null) }
            : null,
        insertAdjacentHTML: (_, html) => (drawn[selector][i] = html),
        appendChild: () => {},
        set innerHTML(html) {
          drawn[selector][i] = html;
        },
      }));
    },
  };
  new Function('document', script)(document);
  process.stdout.write(JSON.stringify(drawn));
});
