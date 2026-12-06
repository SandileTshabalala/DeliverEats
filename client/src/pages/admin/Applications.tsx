import { useCallback, useEffect, useState } from 'react';
import { Check, ClipboardList, Mail, Phone, RefreshCw, Save } from 'lucide-react';
import { toast } from 'react-hot-toast';
import { errorMessage, formatDate } from '../../services/billing';
import { restaurantApplications, type RestaurantApplication, type RestaurantApplicationStatus } from '../../services/restaurantApplications';

const statusOptions: { value: RestaurantApplicationStatus; label: string }[] = [
    { value: 'new', label: 'New' },
    { value: 'in_review', label: 'In review' },
    { value: 'need_info', label: 'Need more information' },
    { value: 'approved', label: 'Approved' },
    { value: 'declined', label: 'Declined' },
];

const statusStyle: Record<RestaurantApplicationStatus, string> = {
    new: 'border-brand-500/30 bg-brand-500/10 text-brand-300',
    in_review: 'border-blue-500/30 bg-blue-500/10 text-blue-300',
    need_info: 'border-yellow-500/30 bg-yellow-500/10 text-yellow-300',
    approved: 'border-green-500/30 bg-green-500/10 text-green-300',
    declined: 'border-gray-600 bg-gray-800 text-gray-400',
};

const menuSizeLabel = (value: RestaurantApplication['menu_size']) => ({
    under_10: 'Under 10 items',
    '10_30': '10–30 items',
    over_30: 'More than 30 items',
}[value]);

const Applications = () => {
    const [applications, setApplications] = useState<RestaurantApplication[]>([]);
    const [drafts, setDrafts] = useState<Record<string, { status: RestaurantApplicationStatus; internal_notes: string }>>({});
    const [loading, setLoading] = useState(true);
    const [saving, setSaving] = useState<string | null>(null);

    const load = useCallback(async () => {
        try {
            const rows = await restaurantApplications.list();
            setApplications(rows);
            setDrafts(Object.fromEntries(rows.map(application => [application.id, {
                status: application.status,
                internal_notes: application.internal_notes ?? '',
            }])));
        } catch (error) {
            toast.error(errorMessage(error, 'Could not load restaurant applications'));
        } finally {
            setLoading(false);
        }
    }, []);

    useEffect(() => { load(); }, [load]);

    const save = async (application: RestaurantApplication) => {
        const draft = drafts[application.id];
        if (!draft) return;
        setSaving(application.id);
        try {
            const updated = await restaurantApplications.update(application.id, {
                status: draft.status,
                internal_notes: draft.internal_notes.trim() || null,
            });
            setApplications(current => current.map(row => row.id === updated.id ? updated : row));
            setDrafts(current => ({ ...current, [updated.id]: { status: updated.status, internal_notes: updated.internal_notes ?? '' } }));
            toast.success('Application updated');
        } catch (error) {
            toast.error(errorMessage(error, 'Could not update the application'));
        } finally {
            setSaving(null);
        }
    };

    if (loading) return <div className="p-8 text-gray-500">Loading applications...</div>;

    const newCount = applications.filter(application => application.status === 'new').length;

    return (
        <div className="space-y-8 animate-in fade-in duration-500">
            <header className="flex flex-col gap-4 sm:flex-row sm:items-end sm:justify-between">
                <div>
                    <div className="flex items-center gap-3">
                        <ClipboardList className="text-brand-400" size={25} />
                        <h1 className="text-3xl font-bold tracking-tight text-white">Restaurant applications</h1>
                    </div>
                    <p className="mt-2 text-gray-400">Review requests from restaurant owners and decide who to onboard.</p>
                </div>
                <button onClick={() => { setLoading(true); load(); }} className="inline-flex items-center justify-center gap-2 rounded-xl border border-gray-700 px-4 py-2.5 text-sm font-bold text-gray-300 hover:border-gray-500 hover:text-white">
                    <RefreshCw size={16} /> Refresh
                </button>
            </header>

            <div className="rounded-2xl border border-brand-500/20 bg-brand-500/5 px-5 py-4 text-sm text-gray-300">
                Approving an application records your decision only. It does not create an account or publish a restaurant. Use <strong className="text-white">Restaurants → Add restaurant</strong> when you are ready to onboard the owner.
            </div>

            <div className="grid grid-cols-2 gap-4 sm:grid-cols-4">
                {[
                    { label: 'Applications', value: applications.length },
                    { label: 'New', value: newCount },
                    { label: 'In review', value: applications.filter(a => a.status === 'in_review').length },
                    { label: 'Need info', value: applications.filter(a => a.status === 'need_info').length },
                ].map(stat => (
                    <div key={stat.label} className="rounded-2xl border border-gray-800 bg-gray-900 p-5">
                        <p className="text-xs font-bold uppercase tracking-widest text-gray-500">{stat.label}</p>
                        <p className="mt-2 text-2xl font-black text-white">{stat.value}</p>
                    </div>
                ))}
            </div>

            {applications.length === 0 ? (
                <div className="rounded-2xl border border-gray-800 bg-gray-900 p-12 text-center">
                    <ClipboardList size={36} className="mx-auto text-gray-600" />
                    <p className="mt-4 font-bold text-white">No applications yet</p>
                    <p className="mt-1 text-sm text-gray-500">New restaurant requests from the landing page will appear here.</p>
                </div>
            ) : (
                <div className="space-y-5">
                    {applications.map(application => {
                        const draft = drafts[application.id] ?? { status: application.status, internal_notes: application.internal_notes ?? '' };
                        return (
                            <article key={application.id} className="rounded-2xl border border-gray-800 bg-gray-900 p-5 sm:p-7">
                                <div className="flex flex-col gap-4 lg:flex-row lg:items-start lg:justify-between">
                                    <div>
                                        <div className="flex flex-wrap items-center gap-3">
                                            <h2 className="text-xl font-black text-white">{application.restaurant_name}</h2>
                                            <span className={`rounded-full border px-3 py-1 text-[10px] font-black uppercase tracking-widest ${statusStyle[application.status]}`}>
                                                {statusOptions.find(option => option.value === application.status)?.label}
                                            </span>
                                        </div>
                                        <p className="mt-1 text-sm text-gray-500">Submitted {formatDate(application.submitted_at)}</p>
                                    </div>
                                    <div className="flex flex-col gap-2 sm:flex-row">
                                        <a href={`mailto:${application.owner_email}?subject=${encodeURIComponent(`Deliver Eats - ${application.restaurant_name} application`)}`} className="inline-flex items-center justify-center gap-2 rounded-lg border border-gray-700 px-3 py-2 text-sm font-semibold text-gray-300 hover:border-brand-500 hover:text-white">
                                            <Mail size={15} /> Email owner
                                        </a>
                                        <a href={`tel:${application.owner_phone.replace(/[^\d+]/g, '')}`} className="inline-flex items-center justify-center gap-2 rounded-lg border border-gray-700 px-3 py-2 text-sm font-semibold text-gray-300 hover:border-brand-500 hover:text-white">
                                            <Phone size={15} /> Call owner
                                        </a>
                                    </div>
                                </div>

                                <dl className="mt-6 grid grid-cols-1 gap-4 border-t border-gray-800 pt-5 text-sm sm:grid-cols-2 lg:grid-cols-3">
                                    <div><dt className="text-xs font-bold uppercase tracking-wider text-gray-500">Owner</dt><dd className="mt-1 text-white">{application.owner_name}</dd></div>
                                    <div><dt className="text-xs font-bold uppercase tracking-wider text-gray-500">Email</dt><dd className="mt-1 break-all text-white">{application.owner_email}</dd></div>
                                    <div><dt className="text-xs font-bold uppercase tracking-wider text-gray-500">Phone</dt><dd className="mt-1 text-white">{application.owner_phone}</dd></div>
                                    <div><dt className="text-xs font-bold uppercase tracking-wider text-gray-500">Address / area</dt><dd className="mt-1 text-white">{application.address}</dd></div>
                                    <div><dt className="text-xs font-bold uppercase tracking-wider text-gray-500">Food type</dt><dd className="mt-1 text-white">{application.cuisine_type}</dd></div>
                                    <div><dt className="text-xs font-bold uppercase tracking-wider text-gray-500">Menu and delivery</dt><dd className="mt-1 text-white">{menuSizeLabel(application.menu_size)} · {application.has_delivery_drivers ? 'Has own drivers' : 'Needs delivery support'}</dd></div>
                                    {application.description && <div className="sm:col-span-2 lg:col-span-3"><dt className="text-xs font-bold uppercase tracking-wider text-gray-500">About the restaurant</dt><dd className="mt-1 whitespace-pre-wrap text-gray-300">{application.description}</dd></div>}
                                </dl>

                                <div className="mt-6 grid grid-cols-1 gap-4 border-t border-gray-800 pt-5 lg:grid-cols-[minmax(12rem,0.7fr)_minmax(0,1.3fr)_auto] lg:items-end">
                                    <div>
                                        <label className="mb-1.5 block text-xs font-bold uppercase tracking-wider text-gray-500" htmlFor={`application-status-${application.id}`}>Review status</label>
                                        <select id={`application-status-${application.id}`} value={draft.status} onChange={event => setDrafts(current => ({ ...current, [application.id]: { ...draft, status: event.target.value as RestaurantApplicationStatus } }))} className="w-full rounded-xl border border-gray-800 bg-gray-950 px-3 py-2.5 text-sm text-white outline-none focus:border-brand-500">
                                            {statusOptions.map(option => <option key={option.value} value={option.value}>{option.label}</option>)}
                                        </select>
                                    </div>
                                    <div>
                                        <label className="mb-1.5 block text-xs font-bold uppercase tracking-wider text-gray-500" htmlFor={`application-notes-${application.id}`}>Internal notes <span className="normal-case font-medium">(only admins see these)</span></label>
                                        <textarea id={`application-notes-${application.id}`} rows={2} maxLength={5000} value={draft.internal_notes} onChange={event => setDrafts(current => ({ ...current, [application.id]: { ...draft, internal_notes: event.target.value } }))} className="w-full resize-y rounded-xl border border-gray-800 bg-gray-950 px-3 py-2.5 text-sm text-white outline-none placeholder:text-gray-600 focus:border-brand-500" placeholder="Call back, menu details, follow-up..." />
                                    </div>
                                    <button onClick={() => save(application)} disabled={saving === application.id} className="inline-flex items-center justify-center gap-2 rounded-xl bg-brand-600 px-5 py-2.5 text-sm font-bold text-white hover:bg-brand-500 disabled:opacity-60">
                                        {saving === application.id ? <RefreshCw size={16} className="animate-spin" /> : application.status === draft.status ? <Save size={16} /> : <Check size={16} />}
                                        {saving === application.id ? 'Saving...' : 'Save review'}
                                    </button>
                                </div>
                                {application.reviewed_at && <p className="mt-3 text-right text-xs text-gray-600">Decision recorded {formatDate(application.reviewed_at)}</p>}
                            </article>
                        );
                    })}
                </div>
            )}
        </div>
    );
};

export default Applications;
