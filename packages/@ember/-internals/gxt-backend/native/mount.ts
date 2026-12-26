// gxt NATIVE layer — the `{{mount "engine-name" model=…}}` keyword: a routeless
// engine rendered where the keyword is. The native twin of classic
// `glimmer/lib/syntax/mount.ts` (the keyword) and
// `glimmer/lib/component-managers/mount.ts` (the component it renders).
//
// Under NATIVE_FLAGS.EMBER_NATIVE the gxt compiler lowers the keyword to
// `$_mount([name], { model }, ctx)` and makes the compiled module import
// `$_mount` from this module (scripts/gxt-alias-map.mjs NATIVE_MOUNT_MODULE,
// the compiler's `mountRuntime`). Nothing else imports it but the runtime
// compiler, so an app whose templates never write `{{mount}}` has none of this
// code: what the keyword needs of the always-loaded native layer, it takes
// through that layer's own surface.
//
// A mount is one outlet level. `$_mount` renders a node that provides an
// outlet state (native/outlet.ts `OUTLET_STATE`) whose level is the mounted
// engine, and the native `Outlet` below it. The outlet does what it does for a
// route: it renders the level in place with no anchor node, replaces it when
// the level's template is another one — here, when the engine name changes —
// and holds an empty comment while there is no engine, as Glimmer leaves one.
// An `{{outlet}}` inside the engine's templates finds no level below it and
// renders nothing.
//
// The level's template is a component made for the engine name. Once per
// render it:
//   - builds the engine instance as a child of the owner of the template the
//     keyword is in (`buildChildEngineInstance`) and boots it; the instance is
//     destroyed with the component's node;
//   - provides the instance as the owner of everything it renders (gxt
//     context `OWNER`), so the names in the engine's templates resolve in the
//     engine;
//   - creates the engine's application controller (`controller:application`,
//     else a generated one) with the `model` argument, and keeps
//     `controller.model` equal to the argument;
//   - renders the engine's `template:application` as an outlet renders a
//     route's: a component with `@model` and `@controller`, a loose template
//     with the controller as `this` and `@model`.
import { DEBUG } from '@glimmer/env';
import type { InternalOwner } from '@ember/-internals/owner';
import { assert } from '@ember/debug';
import type EngineInstance from '@ember/engine/instance';
import { generateControllerFactory } from '@ember/routing/lib/generate_controller';
import {
  $_args,
  $_argThunk,
  $_c,
  $_edp,
  $_fin,
  $_GET_ARGS,
  $_outlet,
  $_tpl,
  effect,
  provideContext,
  registerDestructor,
} from '@lifeart/gxt';
import { unwrapArg } from './args';
import { destroy } from './destroyable';
import { hasInternalComponentManager } from './manager-api';
import { OWNER, ownerOfContext } from './managers';
import { OUTLET_STATE } from './outlet';
import { isLooseTemplate, selfComponent } from './template-factory';

type GxtNode = Record<PropertyKey, unknown> & object;

interface ApplicationController {
  model: unknown;
}

/** The outlet level of a mount (what native/outlet.ts reads of an outlet state). */
interface MountLevel {
  render: { name: string; template: object; controller: undefined; model: undefined };
  outlets: { main: undefined };
}

// The engine's `template:application`: a component, or the template a
// TemplateFactory makes for the engine.
function applicationTemplate(engine: EngineInstance, name: string): object {
  const found = engine.lookup('template:application') as unknown;
  if (found !== undefined && found !== null && hasInternalComponentManager(found as object)) {
    return found as object;
  }
  assert(`The \`${name}\` engine has no \`template:application\` to render.`, found !== undefined);
  if (DEBUG && typeof found !== 'function') {
    // A module namespace object (an invalid module export) has a null
    // prototype and no string form.
    const label =
      typeof (found as { toString?: unknown } | null)?.toString === 'function'
        ? `\`${String(found)}\``
        : 'an unknown object';
    assert(
      `Expected \`template:application\` in the \`${name}\` engine to resolve into ` +
        `a component or a \`TemplateFactory\`, got: ${label}. ` +
        `Most likely an improperly defined class or an invalid module export.`
    );
  }
  return (found as (owner: InternalOwner) => object)(engine);
}

// The component that renders the engine `name` mounted under `owner`: the
// template of the mount's outlet level. `readModel` reads the keyword's
// `model` argument, when it has one.
function mountedEngine(
  owner: InternalOwner,
  name: string,
  readModel: (() => unknown) | undefined
): object {
  return $_tpl(function MountedEngine(this: GxtNode): unknown {
    $_GET_ARGS(this as never, arguments);
    assert('Expected owner to be an EngineInstance', 'buildChildEngineInstance' in owner);
    const engine = (owner as EngineInstance).buildChildEngineInstance(name);
    registerDestructor(this, () => destroy(engine));
    engine.boot();
    provideContext(this as never, OWNER, engine);

    const factory =
      engine.factoryFor('controller:application') ??
      generateControllerFactory(engine, 'application');
    let model = readModel?.();
    const controller = (
      readModel === undefined ? factory.create() : factory.create({ model })
    ) as ApplicationController;
    if (readModel !== undefined) {
      // Runs again when the argument changes. `controller.model` is tracked:
      // it is written only when the argument has another value.
      effect(() => {
        const value = readModel();
        if (value !== model) {
          model = value;
          controller.model = value;
        }
      }, this);
    }

    const template = applicationTemplate(engine, name);
    const args = $_args(
      { model: $_argThunk(() => readModel?.()), controller },
      false,
      $_edp as never
    );
    const component = isLooseTemplate(template) ? selfComponent(template, controller) : template;
    return $_fin([$_c(component as never, args, this as never) as never], this as never);
  });
}

/**
 * The `{{mount}}` keyword, as the gxt compiler calls it: the keyword's
 * positional and named arguments as written (each a literal or a thunk) and
 * the render context the keyword is in.
 */
export function $_mount(
  positional: readonly unknown[],
  named: Readonly<Record<string, unknown>>,
  ctx: object
): unknown {
  assert(
    'You can only pass a single positional argument to the {{mount}} helper, e.g. {{mount "chat-engine"}}.',
    positional.length === 1
  );
  if (DEBUG) {
    const extra = Object.keys(named).filter((key) => key !== 'model');
    assert(
      'You can only pass a `model` argument to the {{mount}} helper, ' +
        'e.g. {{mount "profile-engine" model=this.profile}}. ' +
        `You passed ${extra.join(',')}.`,
      extra.length === 0
    );
  }
  const readModel = 'model' in named ? (): unknown => unwrapArg(named['model']) : undefined;

  return $_c(
    function Mount(this: GxtNode): unknown {
      $_GET_ARGS(this as never, arguments);
      const owner = ownerOfContext(this) as InternalOwner;
      assert('{{mount}} must be used within a component that has an owner', owner !== undefined);
      // The engine name the level was made for; the owner stands for "none yet".
      let mounted: unknown = owner;
      let level: MountLevel | undefined;
      provideContext(this as never, OUTLET_STATE, {
        state: {
          render: undefined,
          outlets: {
            // Read by the outlet below in its own tracking frame, so the outlet
            // follows the name.
            get main(): MountLevel | undefined {
              const name = unwrapArg(positional[0]);
              if (name !== mounted) {
                let next: MountLevel | undefined;
                if (typeof name === 'string') {
                  assert(
                    `You used \`{{mount '${name}'}}\`, but the engine '${name}' can not be found.`,
                    owner.hasRegistration(`engine:${name}`)
                  );
                  next = {
                    render: {
                      name: 'application',
                      template: mountedEngine(owner, name, readModel),
                      controller: undefined,
                      model: undefined,
                    },
                    outlets: { main: undefined },
                  };
                } else {
                  assert(
                    `Invalid engine name '${name}' specified, engine name must be either a string, null or undefined.`,
                    name === null || name === undefined
                  );
                }
                mounted = name;
                level = next;
              }
              return level;
            },
          },
        },
      });
      return $_fin([$_outlet(this as never) as never], this as never);
    } as never,
    $_args({}, false, $_edp as never),
    ctx as never
  );
}
