import { useState } from 'react';
import ThemeToggle from '../components/ThemeToggle';
import { APP_NAME } from '../config/brand';
import Logo from '../components/Logo';
import { FileText as ReportsIcon, BadgePercent, CreditCard } from 'lucide-react';
import NotificationBell from '../components/NotificationBell';
import { Link as ProfileLink } from 'react-router-dom';
import { Outlet, NavLink } from 'react-router-dom';
import { useAuth } from '../context/AuthContext';
import {
  Menu,
  ChevronDown,
  LogOut,
  User as UserIcon,
  LayoutDashboard,
  ShoppingBag,
  UtensilsCrossed,
  Settings,
  X
} from 'lucide-react';
import { clsx } from 'clsx';
import { Users as TeamIcon } from 'lucide-react';
import { toast } from 'react-hot-toast';

const navItems = [
  { name: 'Dashboard', icon: LayoutDashboard, path: '/restaurant/dashboard' },
  { name: 'Orders', icon: ShoppingBag, path: '/restaurant/orders' },
  { name: 'Menus', icon: UtensilsCrossed, path: '/restaurant/menus' },
  { name: 'Promotions', icon: BadgePercent, path: '/restaurant/promotions' },
  { name: 'Team', icon: TeamIcon, path: '/restaurant/team' },
  { name: 'Subscription', icon: CreditCard, path: '/restaurant/subscription' },
  { name: 'Reports', icon: ReportsIcon, path: '/restaurant/reports' },
  { name: 'Settings', icon: Settings, path: '/restaurant/settings' },
];

const RestaurantLayout = () => {
  const { user, logoutUser } = useAuth();
  const [isSidebarOpen, setIsSidebarOpen] = useState(false);
  const [isProfileOpen, setIsProfileOpen] = useState(false);

  const handleLogout = async () => {
    try {
      setIsProfileOpen(false);
      await logoutUser();
      toast.success('Logged out successfully');
    } catch (error) {
      toast.error('Logout failed');
    }
  };

  return (
    <div className="flex h-screen bg-gray-950 text-gray-100 overflow-hidden font-sans">
      {/* Mobile Sidebar Backdrop */}
      {isSidebarOpen && (
        <div
          className="fixed inset-0 bg-black/50 z-40 lg:hidden backdrop-blur-sm"
          onClick={() => setIsSidebarOpen(false)}
        />
      )}

      {/* Sidebar Container */}
      <aside className={clsx(
        "fixed top-0 left-0 bottom-0 w-64 bg-gray-900 border-r border-gray-800 z-50 transition-transform duration-300 transform lg:translate-x-0 lg:static lg:inset-0",
        isSidebarOpen ? "translate-x-0" : "-translate-x-full"
      )}>
        <div className="flex flex-col h-full">
          {/* Logo */}
          <div className="h-16 flex items-center justify-between px-6 border-b border-gray-800">
            <h1 className="flex items-center gap-2"><Logo className="h-9" /><span className="sr-only">{APP_NAME}</span><span className="text-xs font-bold uppercase tracking-widest text-gray-500 mt-1">Kitchen</span></h1>
            <button className="lg:hidden text-gray-400 hover:text-white" onClick={() => setIsSidebarOpen(false)}>
              <X size={20} />
            </button>
          </div>

          {/* Navigation */}
          <nav className="flex-1 overflow-y-auto py-6 px-4 space-y-2">
            {navItems.map((item) => (
              <NavLink
                key={item.path}
                to={item.path}
                onClick={() => setIsSidebarOpen(false)}
                className={({ isActive }) => clsx(
                  "flex items-center space-x-3 px-3 py-2.5 rounded-lg transition-all duration-200 group",
                  isActive
                    ? "bg-brand-500/10 text-brand-500 shadow-[inset_0_0_10px_rgba(242,100,24,0.1)]"
                    : "text-gray-400 hover:text-white hover:bg-gray-800"
                )}
              >
                <item.icon size={20} className={clsx(
                  "transition-colors",
                  "group-hover:text-brand-400"
                )} />
                <span className="font-medium">{item.name}</span>
              </NavLink>
            ))}
          </nav>

          {/* Footer User Info */}
          <div className="p-4 border-t border-gray-800">
            <div className="flex items-center space-x-3 p-2 rounded-lg bg-gray-800/50">
              <div className="w-8 h-8 rounded-full bg-brand-600 flex items-center justify-center text-xs font-bold text-white">
                {user?.name?.charAt(0) || 'R'}
              </div>
              <div className="flex-1 min-w-0">
                <p className="text-sm font-medium text-white truncate">{user?.name || 'Restaurant Admin'}</p>
                <p className="text-xs text-gray-400 truncate">{user?.email}</p>
              </div>
            </div>
          </div>
        </div>
      </aside>

      {/* Main Content Area */}
      <div className="flex-1 flex flex-col min-w-0 overflow-hidden relative">
        {/* Header */}
        <header className="h-16 bg-gray-900/50 backdrop-blur-md border-b border-gray-800 px-4 sm:px-6 flex items-center justify-between z-30">
          <div className="flex items-center space-x-4">
            <button
              className="lg:hidden p-2 text-gray-400 hover:text-white"
              onClick={() => setIsSidebarOpen(true)}
            >
              <Menu size={20} />
            </button>
          </div>

          <div className="flex items-center space-x-2 sm:space-x-4">

            <ThemeToggle />
            <NotificationBell />
            {/* Profile Dropdown */}
            <div className="relative">
              <button
                className="flex items-center space-x-2 p-1 rounded-full hover:bg-gray-800 transition-colors"
                onClick={() => setIsProfileOpen(!isProfileOpen)}
              >
                <div className="w-8 h-8 rounded-full bg-gradient-to-tr from-brand-600 to-brand-400 flex items-center justify-center text-white font-bold text-xs">
                  {user?.name?.charAt(0) || 'R'}
                </div>
                <div className="hidden md:block text-left">
                  <p className="text-xs font-semibold leading-tight">{user?.name || 'Restaurant'}</p>
                  <p className="text-[10px] text-gray-500 leading-tight">Kitchen Admin</p>
                </div>
                <ChevronDown size={14} className="text-gray-500" />
              </button>

              {isProfileOpen && (
                <>
                  <div className="fixed inset-0 z-10" onClick={() => setIsProfileOpen(false)}></div>
                  <div className="absolute right-0 mt-2 w-48 bg-gray-800 border border-gray-700 rounded-xl shadow-2xl py-2 z-20 animate-in fade-in zoom-in duration-200">
                    <ProfileLink to="/restaurant/settings" onClick={() => setIsProfileOpen(false)} className="w-full flex items-center space-x-2 px-4 py-2 text-sm text-gray-300 hover:bg-gray-700 hover:text-white transition-colors">
                      <UserIcon size={16} />
                      <span>My account</span>
                    </ProfileLink>
                    <button
                      className="w-full flex items-center space-x-2 px-4 py-2 text-sm text-red-400 hover:bg-red-500/10 transition-colors mt-1"
                      onClick={handleLogout}
                    >
                      <LogOut size={16} />
                      <span>Logout</span>
                    </button>
                  </div>
                </>
              )}
            </div>
          </div>
        </header>

        {/* Main Scrolling Area */}
        <main className="flex-1 overflow-y-auto bg-[radial-gradient(circle_at_top_right,_var(--tw-gradient-stops))] from-gray-900 via-gray-950 to-gray-950">
          <div className="container mx-auto px-4 sm:px-6 py-8">
            <Outlet />
          </div>
        </main>
      </div>
    </div>
  );
};

export default RestaurantLayout;
