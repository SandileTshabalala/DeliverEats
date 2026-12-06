/**
 * Error reports to Sentry (https://sentry.io). Off unless VITE_SENTRY_DSN is set
 * when the website is built. Sentry's code is only downloaded when it is on.
 *
 * Nothing personal is sent: no cookies, tokens, form contents, or customers'
 * emails / phone numbers / names. Only the account id, to find the order.
 */
type SentryModule = typeof import('@sentry/react');

let sentry: SentryModule | null = null;

const EMAIL = /[\w.+-]+@[\w-]+\.[\w.-]+/g;
const PHONE = /(?<!\d)(?:\+27|0)\d{9}(?!\d)/g;
const SENSITIVE = /pass|token|secret|authorization|cookie|key|signature|email|phone|contact|name|address/i;

const scrubText = (text: string) => text.replace(EMAIL, '[email]').replace(PHONE, '[phone]');

const scrub = (value: unknown): unknown => {
    if (typeof value === 'string') return scrubText(value);
    if (Array.isArray(value)) return value.map(scrub);
    if (value && typeof value === 'object') {
        return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, SENSITIVE.test(k) ? '[removed]' : scrub(v)]));
    }
    return value;
};

export const startMonitoring = async () => {
    const dsn = import.meta.env.VITE_SENTRY_DSN as string | undefined;
    if (!dsn) return;
    try {
        sentry = await import('@sentry/react');
        sentry.init({
            dsn,
            environment: import.meta.env.MODE,
            release: (import.meta.env.VITE_APP_VERSION as string | undefined) ?? undefined,
            sendDefaultPii: false,
            tracesSampleRate: 0,
            beforeSend(event) {
                if (event.request) {
                    delete event.request.cookies;
                    delete event.request.data;
                    if (event.request.headers) event.request.headers = scrub(event.request.headers) as Record<string, string>;
                    if (event.request.url) event.request.url = scrubText(event.request.url);
                    if (typeof event.request.query_string === 'string') event.request.query_string = scrubText(event.request.query_string);
                }
                event.user = event.user?.id ? { id: event.user.id } : undefined;
                if (event.message) event.message = scrubText(event.message);
                event.exception?.values?.forEach(e => { if (e.value) e.value = scrubText(e.value); });
                if (event.extra) event.extra = scrub(event.extra) as Record<string, unknown>;
                return event;
            },
            beforeBreadcrumb(crumb) {
                if (crumb.message) crumb.message = scrubText(crumb.message);
                if (crumb.data) crumb.data = scrub(crumb.data) as Record<string, unknown>;
                return crumb;
            },
        });
    } catch {
        // reporting must never break the website
    }
};

/** Who is signed in (account id and role only) so a report can be matched to an order. */
export const identify = (user: { id: string; role?: string } | null) => {
    sentry?.setUser(user ? { id: user.id } : null);
    sentry?.setTag('role', user?.role ?? 'visitor');
};

export const reportError = (error: unknown, extra?: Record<string, unknown>) => {
    sentry?.captureException(error, extra ? { extra: scrub(extra) as Record<string, unknown> } : undefined);
};
