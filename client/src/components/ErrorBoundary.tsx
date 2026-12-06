import { Component, type ErrorInfo, type ReactNode } from 'react';
import { reportError } from '../monitoring';

/**
 * If a page breaks, show a friendly message with a way out (instead of a blank
 * white page) and send the error to Sentry when error reports are switched on.
 */
export default class ErrorBoundary extends Component<{ children: ReactNode }, { failed: boolean }> {
    state = { failed: false };

    static getDerivedStateFromError() {
        return { failed: true };
    }

    componentDidCatch(error: Error, info: ErrorInfo) {
        reportError(error, { componentStack: info.componentStack ?? '' });
    }

    render() {
        if (!this.state.failed) return this.props.children;
        return (
            <div className="min-h-screen bg-gray-950 flex items-center justify-center p-6">
                <div className="max-w-md text-center space-y-5">
                    <p className="text-sm font-black text-brand-500 uppercase tracking-widest">Something went wrong</p>
                    <h1 className="text-3xl font-black text-white">This page had a problem</h1>
                    <p className="text-gray-400">
                        It is not you. We have been told about it. Reload the page, or go back to the start.
                    </p>
                    <div className="flex flex-col sm:flex-row gap-3 justify-center">
                        <button onClick={() => window.location.reload()}
                            className="px-6 py-3.5 rounded-2xl bg-brand-600 hover:bg-brand-700 text-white font-bold">Reload</button>
                        <a href="/" className="px-6 py-3.5 rounded-2xl bg-gray-900 border border-gray-800 text-white font-bold">Go to the start</a>
                    </div>
                </div>
            </div>
        );
    }
}
