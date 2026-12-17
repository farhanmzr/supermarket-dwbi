"""Streamlit interface: OLTP management, warehouse refresh, analytical reports."""
from datetime import datetime
import math
from html import escape
import pandas as pd
import plotly.express as px
import streamlit as st
import db
from reports import REPORTS, year_bounds

st.set_page_config(page_title='Supermarket BI | Sales Intelligence', page_icon='🛒',
                   layout='wide', initial_sidebar_state='expanded')

GREEN = '#087F68'
NAVY = '#172D3B'
PALETTE = ['#087F68', '#438BB2', '#D6A34C', '#7F83BA', '#D67E71', '#7B9C83']

st.markdown("""<style>
[data-testid="stAppViewContainer"] {background: #F4F7F9;}
[data-testid="stHeader"] {background: rgba(244,247,249,.95);}
.block-container {max-width: 1500px; padding: 2rem 2.8rem 3rem;}
[data-testid="stSidebar"] {border-right: 1px solid #263E4B;}
[data-testid="stSidebar"] [role="radiogroup"] {gap: .35rem;}
[data-testid="stSidebar"] [role="radiogroup"] label {padding: .55rem .65rem; border-radius: 9px;}
[data-testid="stSidebar"] [role="radiogroup"] label:has(input:checked) {background: #294A50;}
[data-testid="stSidebar"] [role="radiogroup"] label:hover {background: #294A50;}
[data-testid="stVerticalBlockBorderWrapper"] {border-radius: 14px;}
[data-testid="stVerticalBlockBorderWrapper"] > div {border-radius: 14px;}
[data-testid="stDataFrame"] {border-radius: 9px; overflow: hidden;}
.bi-brand {display:flex; align-items:center; gap:12px; margin: .2rem 0 1.6rem; color:#F2FAF8;}
.bi-mark {display:grid; place-items:center; width:42px; height:42px; border-radius:12px; background:#0F9A80; color:white; font-size:15px; font-weight:800; letter-spacing:-.04em;}
.bi-brand strong {font-size:17px; display:block; line-height:1.2; color:#F2FAF8;}
.bi-brand small {color:#B0C7CA; font-size:11px;}
.bi-section {color:#087F68; letter-spacing:.12em; font-size:11px; font-weight:750; text-transform:uppercase; margin-bottom:5px;}
.bi-heading {font-size:clamp(25px,3vw,34px); font-weight:760; color:#172D3B; letter-spacing:-.045em; margin:0 0 5px; line-height:1.2;}
.bi-subtitle {font-size:13px; color:#5F7480; line-height:1.55; margin:0 0 15px;}
.bi-kpi {background:#fff; border:1px solid #DFE8EC; border-radius:13px; padding:17px 18px; min-height:128px; box-shadow:0 3px 10px rgba(23,45,59,.035);}
.bi-kpi-top {display:flex; align-items:center; justify-content:space-between; gap:8px; color:#586F7C; font-size:12px; font-weight:650;}
.bi-kpi-icon {display:grid; place-items:center; background:#E7F5F0; color:#087F68; font-size:11px; font-weight:800; border-radius:8px; width:30px; height:29px; flex-shrink:0;}
.bi-kpi-value {color:#172D3B; font-size:clamp(19px,2.1vw,30px); font-weight:770; line-height:1.15; letter-spacing:-.055em; margin:12px 0 6px; overflow-wrap:anywhere; font-variant-numeric:tabular-nums;}
.bi-kpi-note {color:#687F89; font-size:11px;}
.bi-panel-title {font-size:16px; font-weight:720; color:#172D3B; margin:2px 0 2px; letter-spacing:-.02em;}
.bi-panel-note {font-size:12px; color:#617681; margin:0 0 6px;}
.bi-sidebar-caption {font-size:10px; font-weight:700; color:#B0C7CA; letter-spacing:.12em; margin:10px 0 4px;}
.bi-sidebar-foot {border-top:1px solid #37515C; padding-top:15px; margin-top:20px; color:#B0C7CA; font-size:12px; line-height:1.6;}
.bi-dot {display:inline-block; width:8px; height:8px; background:#55C5A7; border-radius:50%; margin-right:6px;}
@media (max-width: 800px) {.block-container {padding: 1.5rem 1rem 2rem;} .bi-kpi {padding:12px; min-height:110px;}}
</style>""", unsafe_allow_html=True)


def heading(section, title, subtitle):
    st.markdown(f'<div class="bi-section">{escape(section)}</div>'
                f'<div class="bi-heading">{escape(title)}</div>'
                f'<p class="bi-subtitle">{escape(subtitle)}</p>', unsafe_allow_html=True)


def panel_title(title, note):
    st.markdown(f'<div class="bi-panel-title">{escape(title)}</div>'
                f'<p class="bi-panel-note">{escape(note)}</p>', unsafe_allow_html=True)


def kpi(label, value, note, icon):
    st.markdown(f'<div class="bi-kpi"><div class="bi-kpi-top">{escape(label)}'
                f'<span class="bi-kpi-icon">{escape(icon)}</span></div>'
                f'<div class="bi-kpi-value">{escape(str(value))}</div>'
                f'<div class="bi-kpi-note">{escape(note)}</div></div>', unsafe_allow_html=True)


def style_chart(fig, height=320, horizontal=False):
    fig.update_layout(template='plotly_white', height=height,
                      paper_bgcolor='rgba(0,0,0,0)', plot_bgcolor='rgba(0,0,0,0)',
                      font=dict(family='Arial, sans-serif', color='#526875', size=12),
                      margin=dict(l=12, r=16, t=18, b=20),
                      legend=dict(orientation='h', yanchor='bottom', y=1.02, x=0),
                      hoverlabel=dict(bgcolor='#172D3B', font_color='white'),
                      bargap=.32)
    fig.update_xaxes(showgrid=horizontal, gridcolor='#E8EEF1', zeroline=False,
                     automargin=True, title_standoff=8)
    fig.update_yaxes(showgrid=not horizontal, gridcolor='#E8EEF1', zeroline=False,
                     automargin=True, title_standoff=8)
    return fig


def plot(fig, key, height=320, horizontal=False):
    st.plotly_chart(style_chart(fig, height, horizontal), key=key, theme=None,
                    config={'displaylogo':False, 'displayModeBar':False, 'responsive':True})


def trend_figure(df, column='monthly_revenue'):
    fig = px.area(df, x='month', y=column, markers=True,
                  labels={'month':'Month', column:'Revenue (RON)'}, color_discrete_sequence=[GREEN])
    fig.update_traces(line=dict(width=2.7), marker=dict(size=5), fillcolor='rgba(8,127,104,.10)',
                      hovertemplate='%{x}<br><b>%{y:,.2f} RON</b><extra></extra>')
    fig.update_xaxes(nticks=7, tickangle=0)
    fig.update_yaxes(tickformat=',.0f')
    return fig


def category_figure(df):
    fig = px.pie(df, names='category_name', values='category_revenue', hole=.65,
                 color_discrete_sequence=PALETTE)
    fig.update_traces(textinfo='percent', textposition='inside',
                      marker=dict(line=dict(color='white', width=2)),
                      hovertemplate='%{label}<br>%{value:,.2f} RON<br>%{percent}<extra></extra>')
    return fig


def frame(role, sql, params=None):
    names, rows = db.query(role, sql, params)
    return pd.DataFrame(rows, columns=names)

def chart_data(df):
    result = df.copy()
    if 'month_key' in result:
        result['month'] = result['month_key'].astype(int).astype(str).str.zfill(6)
        result['month'] = result['month'].str[:4] + '-' + result['month'].str[4:]
    return result

def flash(text):
    st.session_state['notice'] = text
    st.rerun()

def form_fields(names, values, prefix):
    raw = {}
    for name in names:
        value = values.get(name)
        label = name.replace('_', ' ').title()
        key = f'{prefix}:{name}'
        if name in db.REFERENCES:
            options = db.choices(name)
            ids = list(options)
            raw[name] = st.selectbox(label, ids, index=ids.index(int(value)) if value is not None and int(value) in ids else None,
                                     format_func=lambda i, opts=options: f'{i} - {opts[i]}', key=key)
        else:
            if value is None and name in db.DATES:
                value = datetime.now().replace(microsecond=0) if name=='sale_date' else datetime.now().date()
            hint = 'YYYY-MM-DD or YYYY-MM-DD HH:MM:SS' if name in db.DATES else None
            raw[name] = st.text_input(label, value='' if value is None else str(value), help=hint, key=key)
    return raw

def parsed(raw):
    return {name: db.parse_value(name, value) for name, value in raw.items()}

def dashboard():
    heading('Overview / Sales intelligence', 'Sales overview',
            'Monitor supermarket performance across branches, products and reporting periods.')
    _, years = db.query('dw','SELECT DISTINCT year_number FROM dim_date ORDER BY year_number')
    left, right = st.columns([3, 1])
    with left:
        st.caption('Data source: Oracle Data Warehouse · Committed ETL data')
    with right:
        year = st.selectbox('Reporting period', ['All years']+[int(r[0]) for r in years], key='dashboard_year')
    bounds = year_bounds(year)
    row = frame('dw', """SELECT NVL(SUM(revenue),0) revenue, COUNT(DISTINCT sale_id) transactions,
                COUNT(*) items FROM fact_sales WHERE date_key BETWEEN :start_key AND :end_key""", bounds).iloc[0]
    counts = frame('dw', """SELECT (SELECT COUNT(*) FROM dim_product) products,
                (SELECT COUNT(*) FROM dim_store) stores FROM dual""").iloc[0]
    revenue, transactions, items = float(row['revenue']), int(row['transactions']), int(row['items'])
    a,b,c,d = st.columns(4)
    with a: kpi('Total revenue', f'{revenue:,.2f}', 'RON · selected period', 'RON')
    with b: kpi('Transactions', f'{transactions:,}', f'{items:,} sales line items', 'TX')
    with c: kpi('Products', f"{int(counts['products']):,}", 'Current product catalog', 'SKU')
    with d: kpi('Stores', f"{int(counts['stores']):,}", 'Current supermarket branches', 'BR')
    st.write('')
    report_sql = list(REPORTS.values())
    trend = chart_data(frame('dw', report_sql[0], bounds))
    branches = frame('dw', report_sql[2], bounds)
    categories = frame('dw', report_sql[3], bounds)
    col1,col2 = st.columns([1.7,1])
    with col1:
        with st.container(border=True):
            panel_title('Revenue trend', 'Monthly sales performance · RON')
            if not trend.empty:
                plot(trend_figure(trend), 'dashboard_trend', 330)
            else: st.info('No sales for this period.')
    with col2:
        with st.container(border=True):
            panel_title('Category mix', 'Share of total revenue')
            if not categories.empty:
                plot(category_figure(categories), 'dashboard_category', 330)
            else: st.info('No sales for this period.')
    col3,col4 = st.columns([1.7,1])
    with col3:
        with st.container(border=True):
            panel_title('Branch performance', 'Revenue by supermarket branch · RON')
            if not branches.empty:
                fig = px.bar(branches, x='total_revenue', y='store_name', orientation='h',
                             color_discrete_sequence=[GREEN], labels={'total_revenue':'Revenue (RON)', 'store_name':''})
                fig.update_yaxes(autorange='reversed')
                fig.update_xaxes(tickformat=',.0f')
                fig.update_traces(hovertemplate='%{y}<br><b>%{x:,.2f} RON</b><extra></extra>')
                plot(fig, 'dashboard_branches', 300, True)
            else: st.info('No branch sales for this period.')
    with col4:
        with st.container(border=True):
            panel_title('Transaction summary', 'Selected reporting period')
            st.metric('Average transaction', f'{revenue / transactions:,.2f} RON' if transactions else '0.00 RON')
            st.metric('Sales line items', f'{items:,}')
            st.metric('Revenue-leading branch', str(branches.iloc[0]['store_name']) if not branches.empty else '—')
    st.caption('Master-data counts show current warehouse totals. Sales metrics and charts follow the reporting period. Refresh the warehouse after operational changes.')

def management():
    heading('Operations / Master and transaction data', 'OLTP management',
            'Manage all 13 operational tables. Primary keys are immutable; Oracle enforces relationships and constraints.')
    table = st.selectbox('Table', list(db.TABLES), format_func=lambda t:t.upper())
    keys = db.TABLES[table][0]
    search = st.text_input(f'Find by {keys[0]} (optional)', key=f'search:{table}').strip()
    if search and (not search.isdigit() or int(search)<=0):
        st.warning('Enter a positive numeric ID.'); return
    search_id = int(search) if search else None
    size = 25
    _, _, total = db.page(table, size=1, search=search_id)
    max_page = max(1, math.ceil(total/size))
    page_no = st.number_input('Page', min_value=1, max_value=max_page, value=1, step=1, key=f'page:{table}:{search}:{max_page}')
    names, rows, total = db.page(table, offset=(int(page_no)-1)*size, size=size, search=search_id)
    st.write(f'{total:,} matching records')
    st.dataframe(pd.DataFrame(rows, columns=names), hide_index=True)
    action = st.radio('Operation', ['Read','Insert','Update','Delete'], horizontal=True, key=f'action:{table}')
    if action=='Read': return
    if action=='Insert':
        with st.form(f'insert:{table}', clear_on_submit=False):
            raw = form_fields(db.editable(table,True), {}, f'ins:{table}')
            extra = None
            if table=='sale':
                st.subheader('First sale item')
                extra = form_fields(('product_id','quantity','unit_price'), {}, 'ins:first_item')
            if table=='product':
                st.subheader('Initial supplier')
                extra = form_fields(('supplier_id','supply_price'), {}, 'ins:first_supplier')
            submit = st.form_submit_button('Insert record')
        if submit:
            key = db.create(table, parsed(raw), parsed(extra) if extra else None)
            flash(f'Inserted {table.upper()} record: {key}. Run ETL to synchronize the warehouse.')
        return
    if not rows:
        st.info('No record on this page.'); return
    records = [dict(zip(names,row)) for row in rows]
    selected = st.selectbox('Select record on this page', range(len(records)),
                           format_func=lambda i: ' / '.join(f'{k}={records[i][k]}' for k in keys),
                           key=f'selected:{table}:{search}:{page_no}:{action}:{len(records)}')
    old = records[selected]
    pk = {k:int(old[k]) for k in keys}
    tag = ':'.join(str(v) for v in pk.values())
    if action=='Update':
        # Include current values in widget identity so a committed change reloads the form.
        prefix = f'upd:{table}:{tag}:{repr(old)}'
        with st.form(f'update:{table}:{tag}'):
            raw = form_fields(db.editable(table,False),old,prefix)
            submit = st.form_submit_button('Save changes')
        if submit:
            db.update(table,parsed(raw),pk)
            flash(f'Updated {table.upper()} {pk}. Run ETL to synchronize the warehouse.')
    else:
        st.write(old)
        if table=='sale': st.warning('Deleting this sale also deletes its sale items.')
        if table=='product': st.warning('Supplier links are deleted too; existing sale items prevent deletion.')
        confirm = st.checkbox('Confirm deletion', key=f'confirm:{table}:{tag}')
        if st.button('Delete record', disabled=not confirm, key=f'delete:{table}:{tag}'):
            db.delete(table,pk)
            flash(f'Deleted {table.upper()} {pk}. Run ETL to synchronize the warehouse.')

def show_reconciliation(result):
    a,b,c = st.columns(3)
    a.metric('OLTP revenue (RON)', f"{result['source_total']:,.2f}")
    b.metric('DW revenue (RON)', f"{result['dw_total']:,.2f}")
    c.metric('Fact row difference', int(result['source_items']-result['dw_items']))
    st.dataframe(pd.DataFrame(result['checks']),hide_index=True)
    if result['ok']:
        st.success('PASS — Source and warehouse match.')
    else:
        st.warning('Warehouse differs from the OLTP source. Run refresh.')

def synchronization():
    heading('Warehouse / Synchronization', 'ETL and validation',
            'Refresh and reconcile operational records in one transaction. Do not edit OLTP from other sessions during refresh.')
    before = db.reconcile()
    st.subheader('Current reconciliation')
    show_reconciliation(before)
    if st.button('Refresh warehouse',type='primary'):
        with st.spinner('Refreshing and validating warehouse...'):
            after = db.refresh()
        st.session_state['last_etl'] = {'before':before,'after':after,'at':datetime.now().isoformat(timespec='seconds')}
        st.rerun()
    last = st.session_state.get('last_etl')
    if last:
        st.subheader('Last completed refresh')
        st.caption(last['at'])
        st.dataframe(pd.DataFrame([
            {'stage':'Before', 'OLTP items':last['before']['source_items'], 'DW items':last['before']['dw_items'], 'OLTP revenue':last['before']['source_total'],'DW revenue':last['before']['dw_total']},
            {'stage':'After', 'OLTP items':last['after']['source_items'], 'DW items':last['after']['dw_items'], 'OLTP revenue':last['after']['source_total'],'DW revenue':last['after']['dw_total']},
        ]),hide_index=True)
        st.success('Refresh committed after validation.')

def analytics():
    heading('Analytics / Business intelligence', 'Analytics and reports',
            'Explore five analytical reports using live Data Warehouse queries.')
    _, years = db.query('dw','SELECT DISTINCT year_number FROM dim_date ORDER BY year_number')
    col_report, col_year = st.columns([3,1])
    with col_report:
        report = st.selectbox('Report',list(REPORTS))
    with col_year:
        year = st.selectbox('Year',['All years']+[int(r[0]) for r in years])
    df = chart_data(frame('dw',REPORTS[report],year_bounds(year)))
    st.caption('Live query from Oracle Data Warehouse; cumulative revenue starts at the selected period.')
    if df.empty:
        st.info('No results for the selected period.'); return
    if report.startswith('R01'):
        fig = trend_figure(df)
    elif report.startswith('R02'):
        fig = px.bar(df,x='quantity_sold',y='product_name',orientation='h',color_discrete_sequence=[GREEN],labels={'quantity_sold':'Pieces sold','product_name':''})
        fig.update_yaxes(autorange='reversed')
    elif report.startswith('R03'):
        fig = px.bar(df,x='store_name',y='total_revenue',color='city_name',color_discrete_sequence=PALETTE,labels={'total_revenue':'Revenue (RON)','store_name':'Branch','city_name':'City'})
    elif report.startswith('R04'):
        fig = category_figure(df)
    else:
        fig = trend_figure(df, 'cumulative_revenue')
    with st.container(border=True):
        panel_title(report, 'Selected period: ' + str(year))
        plot(fig, f'chart:{report}:{year}', 420, report.startswith('R02'))
    st.subheader('Report data')
    st.dataframe(df,hide_index=True)
    st.download_button('Download report CSV',df.to_csv(index=False).encode(),file_name=report[:3]+'.csv',mime='text/csv')

st.sidebar.markdown('<div class="bi-brand"><div class="bi-mark">BI</div><div><strong>Supermarket BI</strong><small>Sales intelligence</small></div></div>', unsafe_allow_html=True)
st.sidebar.markdown('<div class="bi-sidebar-caption">WORKSPACE</div>', unsafe_allow_html=True)
page_name = st.sidebar.radio('Navigation',['Dashboard','OLTP management','ETL and validation','Analytics and reports'], label_visibility='collapsed')
st.sidebar.markdown('<div class="bi-sidebar-foot">DATA PLATFORM<br>Oracle Database 19c<br>DW&amp;BI · Academic project</div>', unsafe_allow_html=True)
notice = st.session_state.pop('notice',None)
if notice: st.success(notice)
try:
    {'Dashboard':dashboard,'OLTP management':management,'ETL and validation':synchronization,'Analytics and reports':analytics}[page_name]()
except Exception as exc:
    st.error(f'Operation failed: {exc}')
    st.caption('No successful transaction is claimed for a failed operation. Check connection, input values or database constraints.')
