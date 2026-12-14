import { test } from '@playwright/test';
import _ from 'lodash';

/**
 * Compute a value on first use and cache it for the current test attempt
 */
export function lazy<T>(factory: () => T): () => T {
    return _.memoize(factory, () => test.info());
}
