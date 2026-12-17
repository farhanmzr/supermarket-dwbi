"""Streamlit interface: OLTP management, warehouse refresh, analytical reports."""
from datetime import datetime
import math
import pandas as pd
import plotly.express as px
import streamlit as st
import db
from reports import REPORTS, year_bounds

st.set_page_config(page_title='Supermarket BI', layout='wide')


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

def management():
    st.title('OLTP management')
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
    st.title('ETL and validation')
    st.caption('Do not edit OLTP from other sessions during refresh.')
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
    st.title('Analytics and reports')
    _, years = db.query('dw', 'SELECT DISTINCT year_number FROM dim_date ORDER BY year_number')
    col_report, col_year = st.columns([3, 1])
    with col_report:
        report = st.selectbox('Report', list(REPORTS))
    with col_year:
        year = st.selectbox('Year', ['All years'] + [int(r[0]) for r in years])

    names, rows = db.query('dw', REPORTS[report], year_bounds(year))
    df = pd.DataFrame(rows, columns=names)
    if df.empty:
        st.info('No results for the selected period.')
        return

    if report.startswith(('R01', 'R05')):
        month = df['month_key'].astype(int).astype(str).str.zfill(6)
        df['month'] = month.str[:4] + '-' + month.str[4:]
        revenue = 'monthly_revenue' if report.startswith('R01') else 'cumulative_revenue'
        fig = px.area(df, x='month', y=revenue, markers=True,
                      labels={'month': 'Month', revenue: 'Revenue (RON)'})
    elif report.startswith('R02'):
        fig = px.bar(df, x='quantity_sold', y='product_name', orientation='h',
                     labels={'quantity_sold': 'Pieces sold', 'product_name': ''})
        fig.update_yaxes(autorange='reversed')
    elif report.startswith('R03'):
        fig = px.bar(df, x='store_name', y='total_revenue', color='city_name',
                     labels={'total_revenue': 'Revenue (RON)', 'store_name': 'Branch', 'city_name': 'City'})
    else:
        fig = px.pie(df, names='category_name', values='category_revenue', hole=0.65)

    st.plotly_chart(fig)
    st.subheader('Report data')
    st.dataframe(df, hide_index=True)


pages = {
    'OLTP management': management,
    'ETL and validation': synchronization,
    'Analytics and reports': analytics,
}
page_name = st.sidebar.radio('Navigation', list(pages))
notice = st.session_state.pop('notice', None)
if notice:
    st.success(notice)
try:
    pages[page_name]()
except Exception as exc:
    st.error(f'Operation failed: {exc}')
