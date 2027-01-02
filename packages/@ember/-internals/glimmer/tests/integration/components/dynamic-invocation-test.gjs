// A dynamic component invocation follows its value: `<this.definition />`,
// `{{#component this.definition}}`, `<@definition />` and the value of a
// `{{#let}}`, in a `<template>` and in a template string. When the value
// changes, the component of the new value renders in the place of the old
// one, with the invocation's arguments and block; the old component is
// destroyed once and the new one is created once. The values are a class
// with a class-body `<template>`, a template-only `<template>`, a class with
// a template set by `setComponentTemplate`, a curried `(component)`, and
// `null` / `undefined`, which render nothing.
//
// The invocation's block is the component's block, whatever it holds (block
// params, a single value, named blocks) and however the component is named (a
// path, an argument, the name of a `{{#let}}` in any case, a member of the
// item of an `{{#each}}` or of a `(hash)`): the component's `has-block` and
// `has-block-params` tell what the invocation has, and the block follows the
// values it reads. (Not here: a block param that is the only content of the
// block of a `<this.path>` invocation, which the compat backend does not
// render.)
//
// A first value that renders nothing (a component whose template is an empty
// `{{yield}}`) holds the place of the invocation: the next value renders
// there.
import Component from '@glimmer/component';
import { setComponentTemplate } from '@ember/component';
import templateOnly from '@ember/component/template-only';
import { hash } from '@ember/helper';
import { precompileTemplate } from '@ember/template-compilation';
import { tracked } from '@glimmer/tracking';
import { module, test } from 'qunit';
import { setupRenderingTest } from 'ember-qunit';
import { render, settled } from '@ember/test-helpers';

// How many components of each class were created and destroyed.
let counts = {};
function count(event) {
  counts[event] = (counts[event] ?? 0) + 1;
}

class Recorded extends Component {
  constructor(...args) {
    super(...args);
    count(`created ${this.constructor.label}`);
  }
  willDestroy() {
    super.willDestroy(...arguments);
    count(`destroyed ${this.constructor.label}`);
  }
}

class First extends Recorded {
  static label = 'first';
  <template>first({{@name}}{{@extra}}){{yield}}</template>
}

class Second extends Recorded {
  static label = 'second';
  <template>second({{@name}}{{@extra}}){{yield}}</template>
}

const TemplateOnly = <template>only({{@name}}{{@extra}}){{yield}}</template>;

const Registered = setComponentTemplate(
  precompileTemplate('registered({{@name}}{{@extra}}){{yield}}', { strictMode: true }),
  class extends Recorded {
    static label = 'registered';
  }
);

class State {
  @tracked definition = First;
}

// The component whose template has the invocation.
let host = null;
class Host extends Component {
  @tracked definition = First;

  constructor(...args) {
    super(...args);
    host = this;
  }
}

// [the invocation, what its block renders, in a `<template>`, in a template
// string]
const INVOCATIONS = [
  [
    '<this.definition />',
    'block',
    class extends Host {
      <template>
        <this.definition @name='n'>block</this.definition>
      </template>
    },
    setComponentTemplate(
      precompileTemplate('<this.definition @name="n">block</this.definition>', {
        strictMode: true,
      }),
      class extends Host {}
    ),
  ],
  [
    '{{#component this.definition}}',
    'block',
    class extends Host {
      <template>{{#component this.definition name='n'}}block{{/component}}</template>
    },
    setComponentTemplate(
      precompileTemplate('{{#component this.definition name="n"}}block{{/component}}', {
        strictMode: true,
      }),
      class extends Host {}
    ),
  ],
  [
    '<@definition />',
    'block',
    class extends Host {
      <template>
        <@definition @name='n'>block</@definition>
      </template>
    },
    setComponentTemplate(
      precompileTemplate('<@definition @name="n">block</@definition>', { strictMode: true }),
      class extends Host {}
    ),
  ],
  [
    'the value of a {{#let}}',
    'block',
    class extends Host {
      <template>
        {{#let this.definition as |Definition|}}<Definition @name='n'>block</Definition>{{/let}}
      </template>
    },
    setComponentTemplate(
      precompileTemplate(
        '{{#let this.definition as |Definition|}}<Definition @name="n">block</Definition>{{/let}}',
        { strictMode: true }
      ),
      class extends Host {}
    ),
  ],
];

module('A dynamic component invocation follows its value', function (hooks) {
  setupRenderingTest(hooks);

  hooks.beforeEach(function () {
    host = null;
    counts = {};
  });

  for (let [invocation, block, inTag, inString] of INVOCATIONS) {
    for (let [form, Shape] of [
      ['<template>', inTag],
      ['template string', inString],
    ]) {
      test(`${invocation}, ${form}`, async function (assert) {
        let state = new State();
        let text = () => this.element.textContent.replace(/\s+/g, '');
        let change = async (definition) => {
          host.definition = definition;
          state.definition = definition;
          await settled();
        };

        await render(
          <template>
            <Shape @definition={{state.definition}} @curried={{component Second extra='e'}} />
          </template>
        );
        assert.strictEqual(text(), `first(n)${block}`, 'a class with a class-body template');
        assert.deepEqual(counts, { 'created first': 1 }, 'its component is created');

        await change(Second);
        assert.strictEqual(text(), `second(n)${block}`, 'another class with a class-body template');
        assert.deepEqual(
          counts,
          { 'created first': 1, 'destroyed first': 1, 'created second': 1 },
          'the first is destroyed once, the second is created once'
        );

        await change(TemplateOnly);
        assert.strictEqual(text(), `only(n)${block}`, 'a template-only component');
        assert.deepEqual(
          counts,
          { 'created first': 1, 'destroyed first': 1, 'created second': 1, 'destroyed second': 1 },
          'the second is destroyed'
        );

        await change(Registered);
        assert.strictEqual(text(), `registered(n)${block}`, 'a class with a registered template');

        await change(host.args.curried);
        assert.strictEqual(text(), `second(ne)${block}`, 'a curried component');

        await change(null);
        assert.strictEqual(text(), '', 'null renders nothing');

        await change(First);
        assert.strictEqual(text(), `first(n)${block}`, 'a component after null');

        await change(undefined);
        assert.strictEqual(text(), '', 'undefined renders nothing');

        await change(First);
        assert.strictEqual(text(), `first(n)${block}`, 'a component after undefined');
        assert.deepEqual(
          counts,
          {
            'created first': 3,
            'destroyed first': 2,
            'created second': 2,
            'destroyed second': 2,
            'created registered': 1,
            'destroyed registered': 1,
          },
          'each component was created once per value and destroyed when it was replaced'
        );
      });
    }
  }
});

class Params extends Component {
  <template>params[{{yield 'v' 'w'}}]</template>
}

class OtherParams extends Component {
  <template>other[{{yield 'V' 'W'}}]</template>
}

class Named extends Component {
  <template>named[{{yield to='named'}}]default[{{yield}}]</template>
}

class OtherNamed extends Component {
  <template>other[{{yield to='named'}}]default[{{yield}}]</template>
}

// What the invocation has: a block, block params, a block named `named`.
class Blocks extends Component {
  <template>
    {{if (has-block) 'block' 'none'}}/{{if (has-block-params) 'params' 'none'}}/{{if
      (has-block 'named')
      'named'
      'none'
    }}:{{yield 'p'}}
  </template>
}

const OtherBlocks = setComponentTemplate(
  precompileTemplate(
    'other:{{if (has-block) "block" "none"}}/{{if (has-block-params) "params" "none"}}/{{if (has-block "named") "named" "none"}}:{{yield "p"}}',
    { strictMode: true }
  ),
  class extends Component {}
);

// The value the invocation of the test has first.
let firstDefinition = First;
class BlockHost extends Component {
  @tracked definition = firstDefinition;
  @tracked text = 'one';
  rows = [{ row: First }];

  constructor(...args) {
    super(...args);
    host = this;
  }
}

// [the invocation, its first and its next value, the steps (what changes:
// `text` is `this.text`, `next` and `first` the value; and what the template
// shows then), in a `<template>`, in a template string]
const BLOCKS = [
  [
    '<this.definition as |x y|>[{{x}}{{y}}]</this.definition>',
    Params,
    OtherParams,
    [
      ['rendered', 'params[[vw]]'],
      ['next', 'other[[VW]]'],
      ['first', 'params[[vw]]'],
    ],
    class extends BlockHost {
      <template>
        <this.definition as |x y|>[{{x}}{{y}}]</this.definition>
      </template>
    },
    setComponentTemplate(
      precompileTemplate('<this.definition as |x y|>[{{x}}{{y}}]</this.definition>', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '<@definition as |x|>{{x}}</@definition>',
    Params,
    OtherParams,
    [
      ['rendered', 'params[v]'],
      ['next', 'other[V]'],
      ['first', 'params[v]'],
    ],
    class extends BlockHost {
      <template>
        <@definition as |x|>{{x}}</@definition>
      </template>
    },
    setComponentTemplate(
      precompileTemplate('<@definition as |x|>{{x}}</@definition>', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '{{#component this.definition as |x|}}{{x}}{{/component}}',
    Params,
    OtherParams,
    [
      ['rendered', 'params[v]'],
      ['next', 'other[V]'],
      ['first', 'params[v]'],
    ],
    class extends BlockHost {
      <template>{{#component this.definition as |x|}}{{x}}{{/component}}</template>
    },
    setComponentTemplate(
      precompileTemplate('{{#component this.definition as |x|}}{{x}}{{/component}}', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '<this.definition @name="n">{{this.text}}</this.definition>',
    First,
    Second,
    [
      ['rendered', 'first(n)one'],
      ['text', 'first(n)two'],
      ['next', 'second(n)two'],
      ['text', 'second(n)three'],
      ['first', 'first(n)three'],
    ],
    class extends BlockHost {
      <template>
        <this.definition @name='n'>{{this.text}}</this.definition>
      </template>
    },
    setComponentTemplate(
      precompileTemplate('<this.definition @name="n">{{this.text}}</this.definition>', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '<@definition @name="n">{{this.text}}</@definition>',
    First,
    Second,
    [
      ['rendered', 'first(n)one'],
      ['text', 'first(n)two'],
      ['next', 'second(n)two'],
      ['text', 'second(n)three'],
      ['first', 'first(n)three'],
    ],
    class extends BlockHost {
      <template>
        <@definition @name='n'>{{this.text}}</@definition>
      </template>
    },
    setComponentTemplate(
      precompileTemplate('<@definition @name="n">{{this.text}}</@definition>', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '{{#component this.definition name="n"}}{{this.text}}{{/component}}',
    First,
    Second,
    [
      ['rendered', 'first(n)one'],
      ['text', 'first(n)two'],
      ['next', 'second(n)two'],
      ['text', 'second(n)three'],
      ['first', 'first(n)three'],
    ],
    class extends BlockHost {
      <template>{{#component this.definition name='n'}}{{this.text}}{{/component}}</template>
    },
    setComponentTemplate(
      precompileTemplate('{{#component this.definition name="n"}}{{this.text}}{{/component}}', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '<this.definition><:named>N</:named></this.definition>',
    Named,
    OtherNamed,
    [
      ['rendered', 'named[N]default[]'],
      ['next', 'other[N]default[]'],
      ['first', 'named[N]default[]'],
    ],
    class extends BlockHost {
      <template>
        <this.definition><:named>N</:named></this.definition>
      </template>
    },
    setComponentTemplate(
      precompileTemplate('<this.definition><:named>N</:named></this.definition>', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '<this.definition><:named>N</:named><:default>D</:default></this.definition>',
    Named,
    OtherNamed,
    [
      ['rendered', 'named[N]default[D]'],
      ['next', 'other[N]default[D]'],
      ['first', 'named[N]default[D]'],
    ],
    class extends BlockHost {
      <template>
        <this.definition><:named>N</:named><:default>D</:default></this.definition>
      </template>
    },
    setComponentTemplate(
      precompileTemplate(
        '<this.definition><:named>N</:named><:default>D</:default></this.definition>',
        { strictMode: true, scope: () => ({ First, hash }) }
      ),
      class extends BlockHost {}
    ),
  ],
  [
    '<this.definition><:named>{{this.text}}</:named></this.definition>',
    Named,
    OtherNamed,
    [
      ['rendered', 'named[one]default[]'],
      ['text', 'named[two]default[]'],
      ['next', 'other[two]default[]'],
      ['text', 'other[three]default[]'],
    ],
    class extends BlockHost {
      <template>
        <this.definition><:named>{{this.text}}</:named></this.definition>
      </template>
    },
    setComponentTemplate(
      precompileTemplate('<this.definition><:named>{{this.text}}</:named></this.definition>', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '<@definition><:named>N</:named></@definition>',
    Named,
    OtherNamed,
    [
      ['rendered', 'named[N]default[]'],
      ['next', 'other[N]default[]'],
      ['first', 'named[N]default[]'],
    ],
    class extends BlockHost {
      <template>
        <@definition><:named>N</:named></@definition>
      </template>
    },
    setComponentTemplate(
      precompileTemplate('<@definition><:named>N</:named></@definition>', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '<this.definition />',
    Blocks,
    OtherBlocks,
    [
      ['rendered', 'none/none/none:'],
      ['next', 'other:none/none/none:'],
    ],
    class extends BlockHost {
      <template><this.definition /></template>
    },
    setComponentTemplate(
      precompileTemplate('<this.definition />', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '<this.definition></this.definition>',
    Blocks,
    OtherBlocks,
    [
      ['rendered', 'block/none/none:'],
      ['next', 'other:block/none/none:'],
    ],
    // (In a `<template>` the formatter writes an empty block as a
    // self-closing tag.)
    null,
    setComponentTemplate(
      precompileTemplate('<this.definition></this.definition>', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '<this.definition>text</this.definition>',
    Blocks,
    OtherBlocks,
    [
      ['rendered', 'block/none/none:text'],
      ['next', 'other:block/none/none:text'],
    ],
    class extends BlockHost {
      <template>
        <this.definition>text</this.definition>
      </template>
    },
    setComponentTemplate(
      precompileTemplate('<this.definition>text</this.definition>', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '<this.definition>{{this.text}}</this.definition>',
    Blocks,
    OtherBlocks,
    [
      ['rendered', 'block/none/none:one'],
      ['next', 'other:block/none/none:one'],
    ],
    class extends BlockHost {
      <template>
        <this.definition>{{this.text}}</this.definition>
      </template>
    },
    setComponentTemplate(
      precompileTemplate('<this.definition>{{this.text}}</this.definition>', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '<this.definition as |x|>t{{x}}</this.definition>',
    Blocks,
    OtherBlocks,
    [
      ['rendered', 'block/params/none:tp'],
      ['next', 'other:block/params/none:tp'],
    ],
    class extends BlockHost {
      <template>
        <this.definition as |x|>t{{x}}</this.definition>
      </template>
    },
    setComponentTemplate(
      precompileTemplate('<this.definition as |x|>t{{x}}</this.definition>', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '<this.definition><:named>t</:named></this.definition>',
    Blocks,
    OtherBlocks,
    [
      ['rendered', 'none/none/named:'],
      ['next', 'other:none/none/named:'],
    ],
    class extends BlockHost {
      <template>
        <this.definition><:named>t</:named></this.definition>
      </template>
    },
    setComponentTemplate(
      precompileTemplate('<this.definition><:named>t</:named></this.definition>', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '<@definition />',
    Blocks,
    OtherBlocks,
    [
      ['rendered', 'none/none/none:'],
      ['next', 'other:none/none/none:'],
    ],
    class extends BlockHost {
      <template><@definition /></template>
    },
    setComponentTemplate(
      precompileTemplate('<@definition />', { strictMode: true, scope: () => ({ First, hash }) }),
      class extends BlockHost {}
    ),
  ],
  [
    '<@definition>text</@definition>',
    Blocks,
    OtherBlocks,
    [
      ['rendered', 'block/none/none:text'],
      ['next', 'other:block/none/none:text'],
    ],
    class extends BlockHost {
      <template>
        <@definition>text</@definition>
      </template>
    },
    setComponentTemplate(
      precompileTemplate('<@definition>text</@definition>', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '<@definition as |x|>t{{x}}</@definition>',
    Blocks,
    OtherBlocks,
    [
      ['rendered', 'block/params/none:tp'],
      ['next', 'other:block/params/none:tp'],
    ],
    class extends BlockHost {
      <template>
        <@definition as |x|>t{{x}}</@definition>
      </template>
    },
    setComponentTemplate(
      precompileTemplate('<@definition as |x|>t{{x}}</@definition>', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '{{component this.definition}}',
    Blocks,
    OtherBlocks,
    [
      ['rendered', 'none/none/none:'],
      ['next', 'other:none/none/none:'],
    ],
    class extends BlockHost {
      <template>{{component this.definition}}</template>
    },
    setComponentTemplate(
      precompileTemplate('{{component this.definition}}', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '{{#component this.definition}}text{{/component}}',
    Blocks,
    OtherBlocks,
    [
      ['rendered', 'block/none/none:text'],
      ['next', 'other:block/none/none:text'],
    ],
    class extends BlockHost {
      <template>{{#component this.definition}}text{{/component}}</template>
    },
    setComponentTemplate(
      precompileTemplate('{{#component this.definition}}text{{/component}}', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '{{#component this.definition as |x|}}t{{x}}{{/component}}',
    Blocks,
    OtherBlocks,
    [
      ['rendered', 'block/params/none:tp'],
      ['next', 'other:block/params/none:tp'],
    ],
    class extends BlockHost {
      <template>{{#component this.definition as |x|}}t{{x}}{{/component}}</template>
    },
    setComponentTemplate(
      precompileTemplate('{{#component this.definition as |x|}}t{{x}}{{/component}}', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '{{#let this.definition as |Definition|}}<Definition />{{/let}}',
    Blocks,
    OtherBlocks,
    [
      ['rendered', 'none/none/none:'],
      ['next', 'other:none/none/none:'],
    ],
    class extends BlockHost {
      <template>{{#let this.definition as |Definition|}}<Definition />{{/let}}</template>
    },
    setComponentTemplate(
      precompileTemplate('{{#let this.definition as |Definition|}}<Definition />{{/let}}', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '{{#let this.definition as |Definition|}}<Definition>text</Definition>{{/let}}',
    Blocks,
    OtherBlocks,
    [
      ['rendered', 'block/none/none:text'],
      ['next', 'other:block/none/none:text'],
    ],
    class extends BlockHost {
      <template>
        {{#let this.definition as |Definition|}}<Definition>text</Definition>{{/let}}
      </template>
    },
    setComponentTemplate(
      precompileTemplate(
        '{{#let this.definition as |Definition|}}<Definition>text</Definition>{{/let}}',
        { strictMode: true, scope: () => ({ First, hash }) }
      ),
      class extends BlockHost {}
    ),
  ],
  [
    '{{#let this.definition as |row|}}<row @name="n">text</row>{{/let}}',
    First,
    Second,
    [
      ['rendered', 'first(n)text'],
      ['next', 'second(n)text'],
      ['first', 'first(n)text'],
    ],
    class extends BlockHost {
      <template>
        {{#let this.definition as |row|}}<row @name='n'>text</row>{{/let}}
      </template>
    },
    setComponentTemplate(
      precompileTemplate('{{#let this.definition as |row|}}<row @name="n">text</row>{{/let}}', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '{{#let this.definition as |row|}}<row @name="n">{{this.text}}</row>{{/let}}',
    First,
    Second,
    [
      ['rendered', 'first(n)one'],
      ['text', 'first(n)two'],
      ['next', 'second(n)two'],
      ['text', 'second(n)three'],
      ['first', 'first(n)three'],
    ],
    class extends BlockHost {
      <template>
        {{#let this.definition as |row|}}<row @name='n'>{{this.text}}</row>{{/let}}
      </template>
    },
    setComponentTemplate(
      precompileTemplate(
        '{{#let this.definition as |row|}}<row @name="n">{{this.text}}</row>{{/let}}',
        { strictMode: true, scope: () => ({ First, hash }) }
      ),
      class extends BlockHost {}
    ),
  ],
  [
    '{{#let First as |row|}}<row @name="n">text</row>{{/let}}',
    First,
    Second,
    [['rendered', 'first(n)text']],
    class extends BlockHost {
      <template>
        {{#let First as |row|}}<row @name='n'>text</row>{{/let}}
      </template>
    },
    setComponentTemplate(
      precompileTemplate('{{#let First as |row|}}<row @name="n">text</row>{{/let}}', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '{{#let First as |row|}}<row @name="n">{{this.text}}</row>{{/let}}',
    First,
    Second,
    [
      ['rendered', 'first(n)one'],
      ['text', 'first(n)two'],
    ],
    class extends BlockHost {
      <template>
        {{#let First as |row|}}<row @name='n'>{{this.text}}</row>{{/let}}
      </template>
    },
    setComponentTemplate(
      precompileTemplate('{{#let First as |row|}}<row @name="n">{{this.text}}</row>{{/let}}', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '{{#each this.rows as |item|}}<item.row @name="n">text</item.row>{{/each}}',
    First,
    Second,
    [['rendered', 'first(n)text']],
    class extends BlockHost {
      <template>
        {{#each this.rows as |item|}}<item.row @name='n'>text</item.row>{{/each}}
      </template>
    },
    setComponentTemplate(
      precompileTemplate(
        '{{#each this.rows as |item|}}<item.row @name="n">text</item.row>{{/each}}',
        { strictMode: true, scope: () => ({ First, hash }) }
      ),
      class extends BlockHost {}
    ),
  ],
  [
    '{{#each this.rows as |item|}}<item.row @name="n">{{this.text}}</item.row>{{/each}}',
    First,
    Second,
    [
      ['rendered', 'first(n)one'],
      ['text', 'first(n)two'],
    ],
    class extends BlockHost {
      <template>
        {{#each this.rows as |item|}}<item.row @name='n'>{{this.text}}</item.row>{{/each}}
      </template>
    },
    setComponentTemplate(
      precompileTemplate(
        '{{#each this.rows as |item|}}<item.row @name="n">{{this.text}}</item.row>{{/each}}',
        { strictMode: true, scope: () => ({ First, hash }) }
      ),
      class extends BlockHost {}
    ),
  ],
  [
    '{{#let (hash row=this.definition) as |item|}}<item.row @name="n">text</item.row>{{/let}}',
    First,
    Second,
    [
      ['rendered', 'first(n)text'],
      ['next', 'second(n)text'],
      ['first', 'first(n)text'],
    ],
    class extends BlockHost {
      <template>
        {{#let (hash row=this.definition) as |item|}}<item.row @name='n'>text</item.row>{{/let}}
      </template>
    },
    setComponentTemplate(
      precompileTemplate(
        '{{#let (hash row=this.definition) as |item|}}<item.row @name="n">text</item.row>{{/let}}',
        { strictMode: true, scope: () => ({ First, hash }) }
      ),
      class extends BlockHost {}
    ),
  ],
  [
    '{{#let (hash row=this.definition) as |item|}}<item.row @name="n">{{this.text}}</item.row>{{/let}}',
    First,
    Second,
    [
      ['rendered', 'first(n)one'],
      ['text', 'first(n)two'],
      ['next', 'second(n)two'],
      ['text', 'second(n)three'],
      ['first', 'first(n)three'],
    ],
    class extends BlockHost {
      <template>
        {{#let (hash row=this.definition) as |item|}}<item.row
            @name='n'
          >{{this.text}}</item.row>{{/let}}
      </template>
    },
    setComponentTemplate(
      precompileTemplate(
        '{{#let (hash row=this.definition) as |item|}}<item.row @name="n">{{this.text}}</item.row>{{/let}}',
        { strictMode: true, scope: () => ({ First, hash }) }
      ),
      class extends BlockHost {}
    ),
  ],
];

module('The block of a dynamic component invocation', function (hooks) {
  setupRenderingTest(hooks);

  hooks.beforeEach(function () {
    host = null;
  });

  for (let [invocation, first, next, steps, inTag, inString] of BLOCKS) {
    for (let [form, Shape] of [
      ['<template>', inTag],
      ['template string', inString],
    ]) {
      if (Shape === null) continue;

      test(`${invocation}, ${form}`, async function (assert) {
        let state = new State();
        state.definition = first;
        firstDefinition = first;
        let texts = ['two', 'three'];
        let seen = [];

        await render(<template><Shape @definition={{state.definition}} /></template>);
        for (let [change] of steps) {
          if (change === 'text') {
            host.text = texts.shift();
          } else if (change !== 'rendered') {
            let definition = change === 'next' ? next : first;
            host.definition = definition;
            state.definition = definition;
          }
          await settled();
          seen.push([change, this.element.textContent.replace(/\s+/g, '')]);
        }

        assert.deepEqual(seen, steps, 'what the template shows after each change');
      });
    }
  }
});

const EMPTY_DEFINITIONS = [
  ['a template-only component', <template>{{yield}}</template>],
  [
    'a class with a class-body template',
    class extends Component {
      <template>{{yield}}</template>
    },
  ],
  [
    'a class with a registered template',
    setComponentTemplate(
      precompileTemplate('{{yield}}', { strictMode: true }),
      class extends Component {}
    ),
  ],
  [
    'a template-only component with a registered template',
    setComponentTemplate(precompileTemplate('{{yield}}', { strictMode: true }), templateOnly()),
  ],
];

// [the invocation; alone in a `<template>` and in a template string; between
// two texts in a `<template>` and in a template string]
const EMPTY_INVOCATIONS = [
  [
    '<this.definition />',
    class extends BlockHost {
      <template><this.definition /></template>
    },
    setComponentTemplate(
      precompileTemplate('<this.definition />', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
    class extends BlockHost {
      <template>a<this.definition />b</template>
    },
    setComponentTemplate(
      precompileTemplate('a<this.definition />b', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '{{component this.definition}}',
    class extends BlockHost {
      <template>{{component this.definition}}</template>
    },
    setComponentTemplate(
      precompileTemplate('{{component this.definition}}', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
    class extends BlockHost {
      <template>a{{component this.definition}}b</template>
    },
    setComponentTemplate(
      precompileTemplate('a{{component this.definition}}b', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
  [
    '<@definition />',
    class extends BlockHost {
      <template><@definition /></template>
    },
    setComponentTemplate(
      precompileTemplate('<@definition />', { strictMode: true, scope: () => ({ First, hash }) }),
      class extends BlockHost {}
    ),
    class extends BlockHost {
      <template>a<@definition />b</template>
    },
    setComponentTemplate(
      precompileTemplate('a<@definition />b', { strictMode: true, scope: () => ({ First, hash }) }),
      class extends BlockHost {}
    ),
  ],
  [
    'the value of a {{#let}}',
    class extends BlockHost {
      <template>{{#let this.definition as |Definition|}}<Definition />{{/let}}</template>
    },
    setComponentTemplate(
      precompileTemplate('{{#let this.definition as |Definition|}}<Definition />{{/let}}', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
    class extends BlockHost {
      <template>a{{#let this.definition as |Definition|}}<Definition />{{/let}}b</template>
    },
    setComponentTemplate(
      precompileTemplate('a{{#let this.definition as |Definition|}}<Definition />{{/let}}b', {
        strictMode: true,
        scope: () => ({ First, hash }),
      }),
      class extends BlockHost {}
    ),
  ],
];

module('A dynamic component invocation whose first value renders nothing', function (hooks) {
  setupRenderingTest(hooks);

  hooks.beforeEach(function () {
    host = null;
  });

  for (let [
    invocation,
    aloneInTag,
    aloneInString,
    betweenInTag,
    betweenInString,
  ] of EMPTY_INVOCATIONS) {
    for (let [definition, Empty] of EMPTY_DEFINITIONS) {
      for (let [form, Shape, before, after] of [
        ['<template>', aloneInTag, '', ''],
        ['template string', aloneInString, '', ''],
        ['between two texts, <template>', betweenInTag, 'a', 'b'],
        ['between two texts, template string', betweenInString, 'a', 'b'],
      ]) {
        test(`${invocation}: ${definition}, ${form}`, async function (assert) {
          let state = new State();
          state.definition = Empty;
          firstDefinition = Empty;
          let text = () => this.element.textContent.replace(/\s+/g, '');
          let change = async (value) => {
            host.definition = value;
            state.definition = value;
            await settled();
          };

          await render(<template><Shape @definition={{state.definition}} /></template>);
          assert.strictEqual(text(), `${before}${after}`, 'the first value renders nothing');

          await change(First);
          assert.strictEqual(
            text(),
            `${before}first()${after}`,
            'the next value renders in its place'
          );

          await change(Empty);
          assert.strictEqual(text(), `${before}${after}`, 'the first value renders nothing again');

          await change(First);
          assert.strictEqual(text(), `${before}first()${after}`, 'a component renders after it');
        });
      }
    }
  }
});
