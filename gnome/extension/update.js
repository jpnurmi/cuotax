// SPDX-License-Identifier: MIT

/* global TextDecoder */

import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Soup from 'gi://Soup?version=3.0';

import {BUILD_COMMIT} from './build.js';

const API_URL = 'https://api.github.com/repos/jpnurmi/cuotax';
const COMMIT_PATTERN = /^[0-9a-f]{40}$/;

Gio._promisify(Soup.Session.prototype, 'send_and_read_async', 'send_and_read_finish');

export function parseLatestReleaseTag(response) {
    try {
        const release = JSON.parse(response);
        return typeof release.tag_name === 'string' && release.tag_name ? release.tag_name : null;
    } catch {
        return null;
    }
}

export function hasUpdate(response) {
    try {
        const comparison = JSON.parse(response);
        return (
            comparison.status === 'ahead' &&
            Number.isInteger(comparison.ahead_by) &&
            comparison.ahead_by > 0
        );
    } catch {
        return false;
    }
}

export class UpdateChecker {
    constructor(onUpdate, buildCommit = BUILD_COMMIT) {
        this._onUpdate = onUpdate;
        this._buildCommit = buildCommit;
        this._session = new Soup.Session({timeout: 15});
        this._cancellable = null;
    }

    async _fetch(url, cancellable) {
        const message = Soup.Message.new('GET', url);
        message.request_headers.append('Accept', 'application/vnd.github+json');
        message.request_headers.append('User-Agent', 'CuotaX');
        const bytes = await this._session.send_and_read_async(
            message,
            GLib.PRIORITY_DEFAULT,
            cancellable,
        );
        return {
            status: message.status_code,
            body: new TextDecoder().decode(bytes.get_data()),
        };
    }

    async check() {
        if (!COMMIT_PATTERN.test(this._buildCommit) || this._cancellable) return;

        this._cancellable = new Gio.Cancellable();
        try {
            const release = await this._fetch(`${API_URL}/releases/latest`, this._cancellable);
            if (release.status !== Soup.Status.OK) return;
            const tag = parseLatestReleaseTag(release.body);
            if (!tag) return;
            const comparison = await this._fetch(
                `${API_URL}/compare/${this._buildCommit}...${encodeURIComponent(tag)}`,
                this._cancellable,
            );
            if (comparison.status !== Soup.Status.OK) return;
            if (hasUpdate(comparison.body)) this._onUpdate(tag);
        } catch {
            // Update checks are best-effort and should never disturb quota reporting.
        } finally {
            this._cancellable = null;
        }
    }

    destroy() {
        this._cancellable?.cancel();
        this._cancellable = null;
    }
}
