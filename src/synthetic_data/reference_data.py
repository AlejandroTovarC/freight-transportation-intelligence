"""External reference data preparation for synthetic generation."""

from pathlib import Path

import pandas as pd
from config import load_config, validate_config
from copy import deepcopy

CFS_DICTIONARY_PATH = (Path("data") / "reference" / "cfs_2022_pums_data_dictionary.xlsx")
CFS_DATA_PATH = (Path("data") / "reference" / "cfs_2022_pums.csv")


def load_cfs_dictionary(dictionary_path: Path) -> pd.DataFrame:
    
    # File existence
    if not dictionary_path.is_file():
        raise FileNotFoundError(
            f"Dictionary file not found: {dictionary_path}"
        )
    
    cfs_df = pd.read_excel(dictionary_path,
                           sheet_name='Data_Dictionary',
                           dtype={"VALUE_CODE": str},
                           engine='openpyxl')
    
    # Checking if df is empty
    if cfs_df.empty:
        raise ValueError("CFS dictionary is empty.")
    
    
    required_columns = {
        "VARIABLE",
        "COLUMN_NUMBER",
        "VARIABLE_DESCRIPTION",
        "VARIABLE_TYPE",
        "VALUE_CODE",
        "VALUE_LABEL",
        }
    
    missing_columns = required_columns - set(cfs_df.columns)

    if missing_columns:
        raise ValueError(
            f"Missing required columns: {sorted(missing_columns)}"
        )
    
    return cfs_df
    
def extract_classification(dictionary: pd.DataFrame, variable: str) -> pd.DataFrame:
    
    mask = dictionary['VARIABLE'] == variable
    
    classification= dictionary.loc[mask, ['VALUE_CODE', 'VALUE_LABEL']].copy()

    if classification.empty:
        raise ValueError(
            f"No classification found for variable: {variable}"
        )
    
    return classification

def combine_classifications(
    dictionary: pd.DataFrame,
    variables: list[str]
) -> pd.DataFrame:
    """Combine related classifications into a unique lookup."""

    classifications = [
        extract_classification(dictionary, variable)
        for variable in variables
    ]

    return (
        pd.concat(classifications, ignore_index=True)
        .drop_duplicates(subset="VALUE_CODE", keep="first")
        .reset_index(drop=True)
    )

def validate_classification_codes(
    dictionary: pd.DataFrame,
    variable: str,
    configured_codes: list[str]
) -> None:

    classification = extract_classification(dictionary, variable)

    authoritative_codes = set(classification["VALUE_CODE"])

    invalid_codes = set(configured_codes) - authoritative_codes

    if invalid_codes:
        raise ValueError(
            f"Invalid configured {variable} codes: "
            f"{sorted(invalid_codes)}"
        )
        
def validate_network_areas(
    dictionary: pd.DataFrame,
    network: dict
) -> None:
    """Validate configured geographic areas and directional endpoints."""

    origin_codes = set(
        extract_classification(
            dictionary, "ORIG_CFS_AREA"
        )["VALUE_CODE"]
    )

    destination_codes = set(
        extract_classification(
            dictionary, "DEST_CFS_AREA"
        )["VALUE_CODE"]
    )

    # Validate configured facility areas
    valid_area_codes = origin_codes | destination_codes

    configured_areas = set(network["facilities_per_area"])

    invalid_areas = configured_areas - valid_area_codes

    if invalid_areas:
        raise ValueError(
            f"Invalid configured facility areas: "
            f"{sorted(invalid_areas)}"
        )

    # Validate directional area pairs
    for origin, destination in network["area_pairs"]:

        if origin not in origin_codes:
            raise ValueError(
                f"Invalid origin CFS area: {origin}"
            )

        if destination not in destination_codes:
            raise ValueError(
                f"Invalid destination CFS area: {destination}"
            )

def validate_reference_codes(
    dictionary: pd.DataFrame,
    config: dict
) -> None:

    validate_classification_codes(
        dictionary,
        "SCTG",
        config["sampling"]["sctg_codes"]
    )

    validate_classification_codes(
        dictionary,
        "MODE",
        config["sampling"]["mode_codes"]
    )

def prepare_sampling_pool(
    csv_path: Path,
    config: dict,
    chunksize: int = 100_000
) -> pd.DataFrame:
    """Prepare eligible CFS observations for synthetic generation."""

    if not csv_path.is_file():
        raise FileNotFoundError(
            f"CFS dataset not found: {csv_path}"
        )

    sctg_codes = config["sampling"]["sctg_codes"]
    mode_codes = config["sampling"]["mode_codes"]

    area_pairs = {
        tuple(pair)
        for pair in config["network"]["area_pairs"]
    }

    code_columns = {
        "SCTG": str,
        "MODE": str,
        "ORIG_STATE": str,
        "DEST_STATE": str,
        "ORIG_CFS_AREA": str,
        "DEST_CFS_AREA": str,
        "SECTOR": str,
        "HAZMAT": str
    }

    eligible_chunks = []

    for chunk in pd.read_csv(
        csv_path,
        dtype=code_columns,
        chunksize=chunksize
    ):
        # Filter commodity and transportation mode
        mask = (
            chunk["SCTG"].isin(sctg_codes)
            & chunk["MODE"].isin(mode_codes)
        )

        filtered = chunk.loc[mask].copy()

        # Filter directional geographic pairs
        pair_mask = pd.Series(
            [
                (origin, destination) in area_pairs
                for origin, destination in zip(
                    filtered["ORIG_CFS_AREA"],
                    filtered["DEST_CFS_AREA"]
                )
            ],
            index=filtered.index,
            dtype=bool
        )

        filtered = filtered.loc[pair_mask]

        if not filtered.empty:
            eligible_chunks.append(filtered)

    if not eligible_chunks:
        raise ValueError(
            "No CFS observations match the configuration."
        )

    return pd.concat(
        eligible_chunks,
        ignore_index=True
    )

def prepare_reference_lookups(
    dictionary: pd.DataFrame
) -> dict[str, pd.DataFrame]:
    """Prepare authoritative reference datasets."""

    states = combine_classifications(
        dictionary,
        ["ORIG_STATE", "DEST_STATE"]
    ).rename(columns={
        "VALUE_CODE": "state_fips_id",
        "VALUE_LABEL": "state_name"
    })

    areas = combine_classifications(
        dictionary,
        ["ORIG_CFS_AREA", "DEST_CFS_AREA"]
    ).rename(columns={
        "VALUE_CODE": "cfs_area_code",
        "VALUE_LABEL": "area_name"
    })

    sectors = extract_classification(
        dictionary, "SECTOR"
    ).rename(columns={
        "VALUE_CODE": "sector_code_id",
        "VALUE_LABEL": "sector_name"
    })

    commodities = extract_classification(
        dictionary, "SCTG"
    ).rename(columns={
        "VALUE_CODE": "sctg_code_id",
        "VALUE_LABEL": "sctg_name"
    })

    modes = extract_classification(
        dictionary, "MODE"
    ).rename(columns={
        "VALUE_CODE": "mode_code_id",
        "VALUE_LABEL": "mode_name"
    })

    return {
        "state": states,
        "cfs_area": areas,
        "industry_sector": sectors,
        "sctg_commodity": commodities,
        "transport_mode": modes
    }

def prepare_reference_data(
    config: dict,
    dictionary_path: Path = CFS_DICTIONARY_PATH,
    csv_path: Path = CFS_DATA_PATH
) -> dict:
    """Prepare reference lookups and eligible CFS observations."""

    dictionary = load_cfs_dictionary(dictionary_path)

    validate_reference_codes(dictionary, config)

    reference_lookups = prepare_reference_lookups(dictionary)

    sampling_pool = prepare_sampling_pool(csv_path, config)

    return {
        "lookups": reference_lookups,
        "sampling_pool": sampling_pool
    }


if __name__ == "__main__":
    config = load_config(Path("config/synthetic_data.yaml"))
    validate_config(config)

    reference_data = prepare_reference_data(config)

    sampling_pool = reference_data["sampling_pool"]
    reference_lookups = reference_data["lookups"]

    print("Reference preparation successful.")
    print(f"Sampling pool: {sampling_pool.shape}")

    for name, dataframe in reference_lookups.items():
        print(f"{name}: {dataframe.shape}")

    # Essential integrity checks
    assert sampling_pool["SHIPMT_ID"].is_unique
    assert not sampling_pool.isna().any().any()

    for name, dataframe in reference_lookups.items():
        assert dataframe.iloc[:, 0].is_unique, name
        assert dataframe.iloc[:, 0].notna().all(), name

    print("Reference integrity checks passed.")