import {AdminPages,exportBusinesses,type AdminPage} from "./AdminPages";
import { useEffect, useMemo, useState } from "react";
import { BusinessWorkspace, PasswordSetup } from "./BusinessWorkspace";
import { Onboarding } from "./Onboarding";
import type { Session } from "@supabase/supabase-js";
import {
  Activity, ArrowDownRight, ArrowUpRight, Bell, Building2, CheckCircle2,
  ChevronDown, CircleHelp, CreditCard, Download, LayoutDashboard, LifeBuoy,
  LockKeyhole, LogOut, Menu, MoreHorizontal, Plus, Search, Settings, ShieldCheck,
  Store, Users, Wallet, X, Zap, ToggleLeft, ToggleRight, ArrowLeft, Package, Boxes, FileText, Calculator, Receipt, UserRound, Truck, BrainCircuit, BarChart3, Contact, Warehouse, Barcode
} from "lucide-react";
import { hasSupabaseConfig, supabase } from "./lib/supabase";

type Business = {
  id: string; name: string; business_type: string | null; status: string;
  subscription_status: string; created_at: string; gstin?: string | null;
};
type Module = { module_key: string; name: string; description: string; category: string; sort_order: number; is_enabled: boolean };

const demoBusinesses: Business[] = [
  { id: "demo-1", name: "Sharma Hardware", business_type: "Retail · Hardware", status: "active", subscription_status: "paid", created_at: "2026-12-02" },
  { id: "demo-2", name: "Gupta Traders", business_type: "Wholesale · General", status: "active", subscription_status: "pending", created_at: "2026-12-04" },
  { id: "demo-3", name: "Singh Enterprises", business_type: "Distributor", status: "active", subscription_status: "paid", created_at: "2026-12-06" },
  { id: "demo-4", name: "Verma Store", business_type: "Retail · Grocery", status: "suspended", subscription_status: "overdue", created_at: "2026-12-08" }
];

function money(n: number) {
  return new Intl.NumberFormat("en-IN", { style: "currency", currency: "INR", maximumFractionDigits: 0 }).format(n);
}

function Status({ value }: { value: string }) {
  const cls = value === "active" || value === "paid" ? "green" : value === "pending" ? "amber" : "red";
  const label = value.charAt(0).toUpperCase() + value.slice(1);
  return <span className={`status ${cls}`}><i />{label}</span>;
}

function App() {
  const [session, setSession] = useState<Session | null>(null);
  const [loading, setLoading] = useState(Boolean(supabase));
  const [businesses, setBusinesses] = useState<Business[]>(hasSupabaseConfig ? [] : demoBusinesses);
  const [search, setSearch] = useState("");
  const [notice, setNotice] = useState("");
  const [authEmail, setAuthEmail] = useState("");
  const [authPassword, setAuthPassword] = useState("");
  const [authBusy, setAuthBusy] = useState(false);
  const [authError, setAuthError] = useState("");
  const [mobileOpen, setMobileOpen] = useState(false);
  const [selectedBusiness, setSelectedBusiness] = useState<Business | null>(null);

  const [page,setPage]=useState<AdminPage>('Overview');
  const navigate=(p:AdminPage)=>{setPage(p);setSelectedBusiness(null);setOnboarding(false);setMobileOpen(false);window.scrollTo(0,0)};
  useEffect(()=>{window.scrollTo(0,0)},[page,selectedBusiness]);
  const [onboarding,setOnboarding]=useState(false);
  const [revision,setRevision]=useState(0);
  const [setup,setSetup]=useState(new URLSearchParams(location.search).get("setup")==="1" || /type=(invite|recovery)/.test(location.hash));
  useEffect(() => {
    if (!supabase) { setLoading(false); return; }
    supabase.auth.getSession().then(({ data }) => {
      setSession(data.session);
      setLoading(false);
    });
    const { data: listener } = supabase.auth.onAuthStateChange((event, next) => {setSession(next);if(event==="PASSWORD_RECOVERY")setSetup(true)});
    return () => listener.subscription.unsubscribe();
  }, []);

  useEffect(() => {
    if (!session || !supabase) return;
    const role = session.user.app_metadata?.role;
    if (role !== "super_admin") {
      setNotice("This account is not assigned the super_admin role. Ask the platform owner to grant access.");
      setBusinesses([]);
      return;
    }
    supabase.from("organizations")
      .select("id,name,business_type,status,subscription_status,created_at,gstin")
      .order("created_at", { ascending: false })
      .then(({ data, error }) => {
        if (error) setNotice(`Could not load businesses: ${error.message}`);
        else setBusinesses((data ?? []) as Business[]);
      });
  }, [session,revision]);

  const filtered = useMemo(() => businesses.filter(b =>
    `${b.name} ${b.business_type ?? ""} ${b.gstin ?? ""}`.toLowerCase().includes(search.toLowerCase())
  ), [businesses, search]);

  const activeCount = businesses.filter(b => b.status === "active").length;
  const pendingCount = businesses.filter(b => b.subscription_status === "pending" || b.subscription_status === "overdue").length;

  async function signIn(e: React.FormEvent) {
    e.preventDefault(); setAuthError(""); setAuthBusy(true);
    if (!supabase) { setAuthError("Add your Supabase URL and publishable key to .env.local first."); setAuthBusy(false); return; }
    const { error } = await supabase.auth.signInWithPassword({ email: authEmail, password: authPassword });
    if (error) setAuthError(error.message);
    setAuthBusy(false);
  }

  async function signOut() {
    await supabase?.auth.signOut();
    setSession(null);setSelectedBusiness(null);setBusinesses([]);setOnboarding(false);location.hash="";
  }

  if (loading) return <div className="center-screen"><div className="loader" /><p>Loading Munim-jii…</p></div>;

  if (!session && hasSupabaseConfig) return (
    <div className="login-wrap">
      <div className="login-card">
        <Brand />
        <div className="login-heading"><h1>Welcome back</h1><p>Sign in to your business or platform workspace.</p></div>
        <form onSubmit={signIn} className="login-form">
          <label>Email address<input type="email" value={authEmail} onChange={e => setAuthEmail(e.target.value)} placeholder="admin@yourcompany.com" required /></label>
          <label>Password<input type="password" value={authPassword} onChange={e => setAuthPassword(e.target.value)} placeholder="Enter your password" required /></label>
          {authError && <p className="error-text">{authError}</p>}
          <button className="primary-btn full" disabled={authBusy}>{authBusy ? "Signing in…" : "Sign in securely"}</button>
        </form>
        <p className="login-foot"><LockKeyhole size={14} /> Secure Munim-jii account access</p>
      </div>
    </div>
  );

  if(session && setup) return <PasswordSetup onDone={()=>{history.replaceState(null,"",location.pathname);setSetup(false)}}/>;
  if(session && session.user.app_metadata?.role !== "super_admin") return <BusinessWorkspace key={session.user.id} signOut={signOut}/>;
  const sidebar = <aside className={`sidebar ${mobileOpen ? "open" : ""}`}>
    <div className="brand-area"><Brand /><button className="icon-btn mobile-close" onClick={() => setMobileOpen(false)}><X size={18}/></button></div>
    <div className="workspace"><div className="workspace-icon"><ShieldCheck size={18}/></div><div><b>Platform workspace</b><small>Super administrator</small></div><ChevronDown size={15}/></div>
    <p className="nav-label">WORKSPACE</p>
    <nav>
      <button className={`nav-item nav-button ${page === "Overview" && !selectedBusiness ? "selected" : ""}`} onClick={() => navigate("Overview")}><LayoutDashboard size={18}/> Overview</button>
      <button className={`nav-item nav-button ${page==="Businesses"||selectedBusiness ? "selected" : ""}`} onClick={() => navigate("Businesses")}><Building2 size={18}/> Businesses <span className="nav-count">{businesses.length}</span></button>
      <button className={`nav-item nav-button ${page==="Subscriptions"&&!selectedBusiness?"selected":""}`} onClick={()=>navigate("Subscriptions")}><CreditCard size={18}/> Subscriptions</button>
      <button className={`nav-item nav-button ${page==="Revenue & payments"&&!selectedBusiness?"selected":""}`} onClick={()=>navigate("Revenue & payments")}><Wallet size={18}/> Revenue & payments</button>
      <button className={`nav-item nav-button ${page==="Users & access"&&!selectedBusiness?"selected":""}`} onClick={()=>navigate("Users & access")}><Users size={18}/> Users & access</button>
    </nav>
    <p className="nav-label">PLATFORM</p>
    <nav>
      <button className={`nav-item nav-button ${page==="Activity logs"&&!selectedBusiness?"selected":""}`} onClick={()=>navigate("Activity logs")}><Activity size={18}/> Activity logs</button>
      <button className={`nav-item nav-button ${page==="Settings"&&!selectedBusiness?"selected":""}`} onClick={()=>navigate("Settings")}><Settings size={18}/> Settings</button>
    </nav>
    <div className="sidebar-bottom">
      <div className="help-card"><div className="help-icon"><LifeBuoy size={17}/></div><b>Need a hand?</b><p>Visit the setup guide to configure your platform.</p><button onClick={() => setNotice("Setup guide: configure Supabase, create a super_admin account, then add organizations through a trusted server-side workflow.")}>Open setup guide <span>↗</span></button></div>
      {session && <button className="profile-row" onClick={signOut}><div className="avatar">{(session.user.email?.[0] ?? "A").toUpperCase()}</div><div className="profile-copy"><b>{session.user.email}</b><small>Super Admin</small></div><LogOut size={16}/></button>}
    </div>
  </aside>;

  return <div className="app-shell admin-shell">
    {sidebar}
    {mobileOpen && <button className="scrim" aria-label="Close menu" onClick={() => setMobileOpen(false)} />}
    <main className="main-area">
      <header className="topbar">
        <button className="icon-btn mobile-menu" onClick={() => setMobileOpen(true)}><Menu size={20}/></button>
        <button className="icon-btn back-control" aria-label="Back" title="Back" disabled={!onboarding&&!selectedBusiness&&page==="Overview"} onClick={()=>onboarding?setOnboarding(false):selectedBusiness? navigate("Businesses"):navigate("Overview")}><ArrowLeft size={19}/></button><div className="crumb">Platform <span>/</span> <b>{selectedBusiness ? selectedBusiness.name : page}</b></div>
        <div className="top-actions"><span className="env-pill"><i/> {session ? "Signed in" : "Preview mode"}</span><button className="icon-btn" onClick={() => setNotice("No new platform notifications.")}><Bell size={18}/></button><div className="top-avatar">M</div></div>
      </header>
      <div className="page-content">
        {onboarding && session ? <Onboarding organizationId={selectedBusiness?.id} onClose={()=>setOnboarding(false)} onCreated={()=>{setOnboarding(false);setRevision(x=>x+1);setNotice("Business onboarding saved.")}}/> : selectedBusiness && session ? <ModuleManager business={selectedBusiness} onBack={() => navigate("Businesses")} onOwner={()=>setOnboarding(true)} /> : page!=="Overview" ? <AdminPages key={page} page={page} businesses={businesses} email={session?.user.email??""} refresh={()=>setRevision(x=>x+1)} manage={id=>{const b=businesses.find(x=>x.id===id);if(b&&session)setSelectedBusiness(b)}}/> : <>
        <div className="page-heading"><div><div className="eyebrow">{new Date().toLocaleDateString("en-IN",{weekday:"long",day:"numeric",month:"long",year:"numeric",timeZone:"Asia/Kolkata"}).toUpperCase()}</div><h1>Platform overview<span>.</span></h1><p>Here’s what’s happening across your Munim-jii platform.</p></div><button className="primary-btn" onClick={() => session ? setOnboarding(true) : setNotice("Sign in first.")}><Plus size={17}/> Add business</button></div>
        {notice && <div className="notice"><CircleHelp size={17}/><span>{notice}</span><button onClick={() => setNotice("")}><X size={16}/></button></div>}
        {!session && <div className="preview-banner"><Zap size={17}/><span><b>Preview data:</b> You’re viewing the interface with sample businesses. Connect Supabase and sign in as a platform administrator to load live records.</span></div>}
        <section className="metric-grid">
          <Metric title="Total businesses" value={session ? String(businesses.length) : "128"} change={session ? "Live count" : "+12.8%"} icon={<Store size={19}/>} tone="blue" note={session ? "registered accounts" : "vs. last month"}/>
          <Metric title="Active businesses" value={session ? String(activeCount) : "112"} change={session ? "Live count" : "+8.2%"} icon={<CheckCircle2 size={19}/>} tone="green" note="active status"/>
          <Metric title="Payments pending" value={session ? String(pendingCount) : "16"} change="Needs attention" icon={<CreditCard size={19}/>} tone="amber" note="business accounts"/>
          <Metric title="Monthly platform revenue" value={session ? "Not tracked" : money(125000)} change={session ? "Pending integration" : "+14.4%"} icon={<Wallet size={19}/>} tone="purple" note="Current month"/>
        </section>
        <section className="content-grid">
          <div className="panel businesses-panel">
            <div className="panel-head"><div><h2>Businesses</h2><p>Manage every business using your platform.</p></div><button className="text-btn" onClick={() => navigate("Businesses")}>View all <span>→</span></button></div>
            <div className="table-toolbar"><div className="search-box"><Search size={16}/><input value={search} onChange={e => setSearch(e.target.value)} placeholder="Search businesses…" /></div><button className="outline-btn" onClick={() => exportBusinesses(filtered)}><Download size={15}/> Export</button></div>
            <div className="table-scroll"><table><thead><tr><th>BUSINESS</th><th>STATUS</th><th>PAYMENT</th><th>JOINED</th><th></th></tr></thead><tbody>
              {filtered.map(b => <tr key={b.id}><td><div className="business-cell"><div className="business-logo">{b.name.slice(0,1)}</div><div><b>{b.name}</b><small>{b.business_type ?? "Business account"}</small></div></div></td><td><Status value={b.status}/></td><td><Status value={b.subscription_status}/></td><td className="date-cell">{new Date(b.created_at).toLocaleDateString("en-IN",{day:"2-digit",month:"short",year:"numeric"})}</td><td><button className="icon-btn small" aria-label={`Manage ${b.name}`} onClick={() => setSelectedBusiness(b)}><MoreHorizontal size={18}/></button></td></tr>)}
              {filtered.length === 0 && <tr><td colSpan={5} className="empty-state">No businesses found.</td></tr>}
            </tbody></table></div>
            <div className="table-foot">Showing <b>{filtered.length}</b> business accounts</div>
          </div>
          <div className="right-column">
            <div className="panel health-panel"><div className="panel-head"><div><h2>Platform health</h2><p>Service monitoring is not configured.</p></div></div><div className="health-score"><div className="health-ring"><span>—</span></div><div><b>Health not monitored</b><small>No automated service checks yet.</small></div></div><div className="health-line"><span>Authentication</span><span>Not checked</span></div><div className="health-line"><span>Database</span><span>Not checked</span></div><div className="health-line"><span>Storage</span><span>Not checked</span></div></div>
            <div className="panel quick-panel"><div className="panel-head"><div><h2>Quick actions</h2><p>Common platform tasks.</p></div></div><button onClick={() => session ? setOnboarding(true) : setNotice("Sign in first.")}><span className="quick-icon blue-bg"><Plus size={17}/></span><span><b>Add a business</b><small>Create a new tenant account</small></span><span className="quick-arrow">→</span></button><button onClick={() => navigate("Subscriptions")}><span className="quick-icon purple-bg"><CreditCard size={17}/></span><span><b>Manage subscriptions</b><small>Plans, renewals and invoices</small></span><span className="quick-arrow">→</span></button><button onClick={() => navigate("Settings")}><span className="quick-icon amber-bg"><Settings size={17}/></span><span><b>Platform settings</b><small>Branding and configuration</small></span><span className="quick-arrow">→</span></button></div>
          </div>
        </section>
        <footer className="footer"><span>© 2026 Munim-jii. All rights reserved.</span><span>Built for better business <b>♥</b></span></footer>
        </>}
      </div>
    </main>
  </div>;
}

const moduleIcons: Record<string, React.ReactNode> = {
  billing_invoices: <FileText size={18}/>, inventory_management: <Boxes size={18}/>,
  purchase_management: <Package size={18}/>, accounting: <Calculator size={18}/>,
  gst_reports: <Receipt size={18}/>, customer_management: <UserRound size={18}/>,
  supplier_management: <Truck size={18}/>, ai_assistant: <BrainCircuit size={18}/>,
  advanced_analytics: <BarChart3 size={18}/>, employee_management: <Contact size={18}/>,
  multi_warehouse: <Warehouse size={18}/>, barcode_management: <Barcode size={18}/>
};

function ModuleManager({business,onBack,onOwner}:{business:Business;onBack:()=>void;onOwner:()=>void}) {
  const [modules,setModules] = useState<Module[]>([]);
  const [loadingModules,setLoadingModules] = useState(true);
  const [busyKey,setBusyKey] = useState("");
  const [error,setError] = useState("");
  const [saved,setSaved] = useState("");
  useEffect(() => {
    let alive=true;
    async function load(){
      if(!supabase) return;
      setLoadingModules(true); setError("");
      const [{data:catalog,error:catalogError},{data:permissions,error:permissionError}] = await Promise.all([
        supabase.from("module_catalog").select("module_key,name,description,category,sort_order").order("sort_order"),
        supabase.from("organization_module_permissions").select("module_key,is_enabled").eq("organization_id",business.id)
      ]);
      if(!alive) return;
      if(catalogError || permissionError){setError(catalogError?.message ?? permissionError?.message ?? "Could not load modules.");setLoadingModules(false);return;}
      const map=new Map((permissions??[]).map((p:any)=>[p.module_key,p.is_enabled]));
      setModules((catalog??[]).map((m:any)=>({...m,is_enabled:map.get(m.module_key) ?? false})));
      setLoadingModules(false);
    }
    load(); return ()=>{alive=false};
  },[business.id]);
  async function toggle(module:Module){
    if(!supabase) return;
    setBusyKey(module.module_key);setError("");setSaved("");
    const next=!module.is_enabled;
    const {data,error:invokeError}=await supabase.functions.invoke("admin-update-module-permission",{body:{organization_id:business.id,module_key:module.module_key,is_enabled:next}});
    if(invokeError || data?.error){setError(data?.error ?? invokeError?.message ?? "Could not save permission.");setBusyKey("");return;}
    setModules(current=>current.map(m=>m.module_key===module.module_key?{...m,is_enabled:next}:m));
    setSaved(`${module.name} ${next?"enabled":"disabled"} successfully.`);setBusyKey("");
  }
  const enabledCount=modules.filter(m=>m.is_enabled).length;
  return <>
    <div className="module-heading"><div><button className="back-link" onClick={onBack}><ArrowLeft size={15}/> Back to businesses</button><div className="eyebrow">BUSINESS CONFIGURATION</div><h1>{business.name}<span>.</span></h1><p>Control which features this business can access.</p></div><div className="module-summary"><b>{enabledCount} / {modules.length}</b><small>modules enabled</small></div></div>
    <button className="outline-btn" onClick={onOwner}>Assign owner</button><div className="module-info"><ShieldCheck size={18}/><span>Changes are saved to Supabase immediately. Disabled modules are also blocked by database authorization policies when protected tables use <code>has_org_module()</code>.</span></div>
    {error && <div className="notice"><CircleHelp size={16}/><span>{error}</span></div>}{saved && <div className="saved-message"><CheckCircle2 size={16}/>{saved}</div>}
    {loadingModules ? <div className="panel loading-panel">Loading business modules…</div> : <div className="module-grid">{modules.map(m=><div className={`module-card ${m.is_enabled?"is-enabled":"is-disabled"}`} key={m.module_key}><div className="module-card-top"><div className="module-icon">{moduleIcons[m.module_key] ?? <Package size={18}/>}</div><button className={`module-toggle ${m.is_enabled?"on":"off"}`} disabled={busyKey===m.module_key} onClick={()=>toggle(m)} aria-label={`${m.is_enabled?"Disable":"Enable"} ${m.name}`}>{busyKey===m.module_key?<span className="tiny-spinner"/>:m.is_enabled?<ToggleRight size={26}/>:<ToggleLeft size={26}/>}</button></div><b>{m.name}</b><p>{m.description}</p><span className={`module-state ${m.is_enabled?"enabled":"disabled"}`}>{m.is_enabled?"Enabled":"Disabled"}</span></div>)}</div>}
  </>;
}

function Brand() {
  return <div className="brand"><div className="brand-mark"><span>म</span></div><div><b>Munim-jii</b><small>BUSINESS CONTROL</small></div></div>;
}
function Metric({title,value,change,icon,tone,note}:{title:string;value:string;change:string;icon:React.ReactNode;tone:string;note:string}) {
  return <div className="metric-card"><div className="metric-top"><span>{title}</span><span className={`metric-icon ${tone}`}>{icon}</span></div><div className="metric-value">{value}</div><div className="metric-bottom"><span className={change.startsWith("+")?"positive":""}>{change.startsWith("+")?<ArrowUpRight size={14}/>:null}{change}</span><small>{note}</small></div></div>;
}

export default App;
