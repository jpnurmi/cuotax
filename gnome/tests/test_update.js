import {hasUpdate, parseComparison, parseLatestReleaseTag} from '../extension/update.js';

function assertEqual(actual, expected) {
    if (actual !== expected)
        throw new Error(`Expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`);
}

assertEqual(hasUpdate('{"status":"ahead","ahead_by":2}'), true);
assertEqual(hasUpdate('{"status":"behind","ahead_by":2}'), false);
assertEqual(hasUpdate('{"status":"ahead","ahead_by":0}'), false);
assertEqual(hasUpdate('{"status":"ahead","ahead_by":"2"}'), false);
assertEqual(hasUpdate('not json'), false);
assertEqual(parseComparison('{"status":"ahead","ahead_by":2}'), true);
assertEqual(parseComparison('{"status":"behind","ahead_by":2}'), false);
assertEqual(parseComparison('{"status":"ahead"}'), null);
assertEqual(parseComparison('not json'), null);
assertEqual(parseLatestReleaseTag('{"tag_name":"v0.1.0"}'), 'v0.1.0');
assertEqual(parseLatestReleaseTag('{"tag_name":""}'), null);
assertEqual(parseLatestReleaseTag('not json'), null);
