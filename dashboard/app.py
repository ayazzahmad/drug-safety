"""Dashboard over the exported signal results. Needs no database.

Run: streamlit run dashboard/app.py
"""
from pathlib import Path

import altair as alt
import pandas as pd
import streamlit as st

HERE = Path(__file__).resolve().parent

st.set_page_config(page_title="Drug safety signals", layout="wide")


@st.cache_data
def load():
    signals = pd.read_csv(HERE / "signals.csv.gz", keep_default_na=False)
    pairs = pd.read_csv(HERE / "benchmark.csv")
    return signals, pairs


signals, pairs = load()

st.title("Drug safety signals")
st.caption("FDA adverse event reports, October 2025 to September 2026")
st.warning("A signal means a reaction is reported unusually often with a drug. It does not show "
           "that the drug caused it, or how common it is. This is not medical advice.")

for column, (label, value) in zip(st.columns(4), (
        ("Deduplicated cases", "1.5M"), ("Months of data", "12"),
        ("Benchmark pairs tested", f"{len(pairs)}"), ("Ranking quality (AUC)", "0.80"))):
    column.metric(label, value)

with st.expander("How it works"):
    st.markdown("""
1. **Load** four quarters of FDA adverse event files into PostgreSQL.
2. **Clean** with dbt: keep the latest version of each case, remove deleted cases, group drug names by active ingredient.
3. **Compare** in SQL: is this reaction reported more often with this drug than with other drugs?
4. **Test** the rules against published known risks and pairs with no known link.

AUC is the chance that a known risk scores higher than a pair with no known link (0.5 is guessing, 1.0 is perfect).

[Code and method on GitHub](https://github.com/ayazzahmad/drug-safety) · Built by Ayaz Ahmad
""")

explore, reliability = st.tabs(["Explore a drug", "How reliable is it?"])

with explore:
    drugs = sorted(signals["ingredient"].unique())
    default = drugs.index("CLOZAPINE") if "CLOZAPINE" in drugs else 0
    drug = st.selectbox("Drug (active ingredient)", drugs, index=default)
    left, right = st.columns(2)
    min_cases = left.slider("Minimum number of cases", 3, 100, 10)
    only_signals = right.checkbox("Show signals only", value=True)

    rows = signals[(signals["ingredient"] == drug) & (signals["cases"] >= min_cases)]
    if only_signals:
        rows = rows[rows["is_ic_signal"] == "t"]
    rows = rows.sort_values("ic_lower_95", ascending=False)

    if rows.empty:
        st.info("No reactions match these filters. Try a lower minimum number of cases.")
    else:
        st.subheader("Strongest 15 reactions")
        st.caption("Ranked by the cautious score: higher means stronger evidence that the reaction is over-reported. "
                   "It does not measure how severe or likely the reaction is.")
        chart = alt.Chart(rows.head(15)).mark_bar().encode(
            x=alt.X("ic_lower_95:Q", title="Score"),
            y=alt.Y("reaction:N", sort="-x", title=None,
                    axis=alt.Axis(labelLimit=420)),  # long reaction names stay readable
            tooltip=[alt.Tooltip("reaction:N", title="Reaction"), alt.Tooltip("cases:Q", title="Cases"),
                     alt.Tooltip("ic_lower_95:Q", title="Score")])
        st.altair_chart(chart, width="stretch")
        st.subheader(f"All {len(rows):,} matching reactions")
        st.dataframe(
            rows[["reaction", "cases", "prr", "ror", "ic", "ic_lower_95"]],
            hide_index=True, width="stretch",
            column_config={
                "reaction": "Reaction",
                "cases": st.column_config.NumberColumn("Cases", help="Reports listing both the drug and the reaction"),
                "prr": st.column_config.NumberColumn("Times more common (PRR)", help="Share of this drug's reports with the reaction, divided by the share for other drugs"),
                "ror": st.column_config.NumberColumn("Odds ratio (ROR)", help="Odds of the reaction with this drug compared with other drugs"),
                "ic": st.column_config.NumberColumn("Surprise score (IC)", help="How far observed reports exceed what chance would predict, on a log scale"),
                "ic_lower_95": st.column_config.NumberColumn("Cautious score", help="Lower 95% bound of IC. Above zero counts as a signal")})
        st.caption("Hover over a column heading to see what it means.")

with reliability:
    st.write("The same rules were scored on published drug-outcome pairs (OMOP reference set): "
             "some are known risks, others have no known link.")
    known = pairs["is_known_risk"] == 1
    flagged = pairs["ic_flag"] == "t"
    a, b, c = st.columns(3)
    a.metric("Flags that were correct", f"{(flagged & known).sum() / flagged.sum():.0%}")
    b.metric("Known risks caught", f"{(flagged & known).sum() / known.sum():.0%}")
    c.metric("False alarms", f"{(flagged & ~known).sum() / (~known).sum():.0%}")
    st.caption(f"{len(pairs)} pairs: {known.sum()} known risks, {(~known).sum()} with no known link. "
               "These figures apply to the benchmark pairs, not to every signal shown.")
