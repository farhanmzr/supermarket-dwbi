from datetime import datetime
import math
import pandas as pd
import plotly.express as px
import streamlit as st
import db
from reports import REPORTS, year_bounds

st.set_page_config(page_title='Supermarket BI', layout='wide')


def flash(text):
    st.session_state['notice'] = text + '. Run ETL to synchronize the warehouse.'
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
            raw[name] = st.selectbox(label, ids, index=ids.index(value) if value in options else None, key=key,
                                     format_func=lambda i, opts=options: f'{i} - {opts[i]}')
            continue
        if name in db.DATES and value is None:
            now = datetime.now().replace(microsecond=0)
            value = now if name == 'sale_date' else now.date()
        hint = 'YYYY-MM-DD or YYYY-MM-DD HH:MM:SS' if name in db.DATES else None
        raw[name] = st.text_input(label, value='' if value is None else str(value), help=hint, key=key)
    return raw

def parsed(raw):
    return {name: db.parse_value(name, value) for name, value in raw.items()}

def insert_form(table):
    with st.form(f'insert:{table}'):
        raw = form_fields(db.editable(table, True), {}, f'ins:{table}')
        extra = {}
        if table in db.CHILDREN:
            st.subheader('First sale item' if table == 'sale' else 'Initial supplier')
            fields = db.editable(db.CHILDREN[table], True)[1:]
            extra = form_fields(fields, {}, f'child:{table}')
        if st.form_submit_button('Insert record'):
            key = db.create(table, parsed(raw), parsed(extra))
            flash(f'Inserted {table.upper()} record: {key}')

def management():
    table = st.selectbox('Table', list(db.TABLES), format_func=str.upper)
    keys = db.TABLES[table][0]
    search = st.text_input(f'Find by {keys[0]} (optional)', key=f'search:{table}').strip()
    if search and (not search.isdecimal() or int(search) <= 0):
        return st.warning('Enter a positive numeric ID.')

    page_key = f'page:{table}:{search}'
    page_no = st.session_state.get(page_key, 1)
    names, rows, total = db.page(table, (page_no - 1) * db.PAGE_SIZE, search=int(search) if search else None)
    max_page = max(1, math.ceil(total / db.PAGE_SIZE))
    if page_no > max_page:
        st.session_state[page_key] = max_page
        st.rerun()
    st.number_input('Page', min_value=1, max_value=max_page, step=1, key=page_key)
    st.write(f'{total:,} matching records')
    st.dataframe(pd.DataFrame(rows, columns=names), hide_index=True)
    action = st.radio('Operation', ['Read', 'Insert', 'Update', 'Delete'], horizontal=True, key=f'action:{table}')
    if action == 'Read':
        return
    if action == 'Insert':
        return insert_form(table)
    if not rows:
        return st.info('No record on this page.')

    records = [dict(zip(names, row)) for row in rows]
    old = st.selectbox('Select record on this page', records,
                       format_func=lambda row: ' / '.join(f'{k}={row[k]}' for k in keys),
                       key=f'selected:{table}:{search}:{page_no}:{action}:{len(records)}')
    pk = {k: int(old[k]) for k in keys}
    tag = f'{table}:{pk}'
    if action == 'Update':
        with st.form(f'update:{tag}'):
            raw = form_fields(db.editable(table, False), old, f'upd:{tag}:{old}')
            if st.form_submit_button('Save changes'):
                db.update(table, parsed(raw), pk)
                flash(f'Updated {table.upper()} {pk}')
    else:
        st.write(old)
        if table == 'sale':
            st.warning('Deleting this sale also deletes its sale items.')
        if table == 'product':
            st.warning('Supplier links are deleted too; existing sale items prevent deletion.')
        confirm = st.checkbox('Confirm deletion', key=f'confirm:{tag}')
        if st.button('Delete record', disabled=not confirm, key=f'delete:{tag}'):
            db.delete(table, pk)
            flash(f'Deleted {table.upper()} {pk}')

def show_reconciliation(result):
    a, b, c = st.columns(3)
    a.metric('OLTP revenue (RON)', f"{result['source_total']:,.2f}")
    b.metric('DW revenue (RON)', f"{result['dw_total']:,.2f}")
    c.metric('Fact row difference', result['source_items'] - result['dw_items'])
    st.dataframe(pd.DataFrame(result['checks']), hide_index=True)
    if result['ok']:
        st.success('PASS — Source and warehouse match.')
    else:
        st.warning('Warehouse differs from the OLTP source. Run refresh.')

def synchronization():
    st.caption('Do not edit OLTP from other sessions during refresh.')
    st.subheader('Current reconciliation')
    summary = st.container()
    current = db.reconcile()
    if st.button('Refresh warehouse', type='primary'):
        with st.spinner('Refreshing and validating warehouse...'):
            after = db.refresh()
        stages = [{'stage': stage, 'OLTP items': data['source_items'], 'DW items': data['dw_items'],
                   'OLTP revenue': data['source_total'], 'DW revenue': data['dw_total']}
                  for stage, data in [('Before', current), ('After', after)]]
        st.session_state['last_etl'] = datetime.now().isoformat(timespec='seconds'), stages
        current = after
    with summary:
        show_reconciliation(current)
    if last := st.session_state.get('last_etl'):
        timestamp, stages = last
        st.subheader('Last completed refresh')
        st.caption(timestamp)
        st.dataframe(pd.DataFrame(stages), hide_index=True)
        st.success('Refresh committed after validation.')

def analytics():
    _, years = db.query('dw', 'SELECT DISTINCT year_number FROM dim_date ORDER BY year_number')
    col_report, col_year = st.columns([3, 1])
    report = col_report.selectbox('Report', list(REPORTS))
    year = col_year.selectbox('Year', ['All years'] + [int(r[0]) for r in years])

    names, rows = db.query('dw', REPORTS[report], year_bounds(year))
    df = pd.DataFrame(rows, columns=names)
    if df.empty:
        return st.info('No results for the selected period.')

    if 'month_key' in df:
        df['month'] = pd.to_datetime(df['month_key'].astype(str), format='%Y%m').dt.strftime('%Y-%m')
        revenue = 'cumulative_revenue' if 'cumulative_revenue' in df else 'monthly_revenue'
        fig = px.area(df, x='month', y=revenue, markers=True,
                      labels={'month': 'Month', revenue: 'Revenue (RON)'})
    elif 'quantity_sold' in df:
        fig = px.bar(df, x='quantity_sold', y='product_name', orientation='h',
                     labels={'quantity_sold': 'Pieces sold', 'product_name': ''})
        fig.update_yaxes(autorange='reversed')
    elif 'store_name' in df:
        fig = px.bar(df, x='store_name', y='total_revenue', color='city_name',
                     labels={'total_revenue': 'Revenue (RON)', 'store_name': 'Branch', 'city_name': 'City'})
    else:
        fig = px.pie(df, names='category_name', values='category_revenue', hole=0.65)

    st.plotly_chart(fig)
    st.subheader('Report data')
    st.dataframe(df, hide_index=True)


pages = {'OLTP management': management, 'ETL and validation': synchronization,
         'Analytics and reports': analytics}
page_name = st.sidebar.radio('Navigation', list(pages))
if notice := st.session_state.pop('notice', None):
    st.success(notice)
st.title(page_name)
try:
    pages[page_name]()
except Exception as exc:
    st.error(f'Operation failed: {exc}')
