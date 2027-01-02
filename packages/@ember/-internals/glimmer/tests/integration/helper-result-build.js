// Whether this is the native build, for template-tag-helper-result-test.gjs:
// a GXT build whose test files are not built for compat. The build constant is
// replaced in a module that parses as JavaScript, which a `.gjs` file does
// not.
import { GXT_RENDERING } from 'internal-test-helpers';

export const nativeBuild = GXT_RENDERING && !__GXT_MODE__;
