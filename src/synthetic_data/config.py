'''
Synthetic Data Generation Configuration
'''

from datetime import date
from math import isfinite
from pathlib import Path

import yaml


class UniqueKeyLoader(yaml.SafeLoader):
    """Reject duplicate YAML mapping keys."""

    def construct_mapping(self, node, deep=False):
        self.flatten_mapping(node)
        seen_keys = set()

        for key_node, _ in node.value:
            key = self.construct_object(key_node, deep=deep)

            if key in seen_keys:
                raise ValueError(f"Duplicate YAML key: {key}")

            seen_keys.add(key)

        return super().construct_mapping(node, deep=deep)


def load_config(config_path: Path) -> dict:
    """Load the synthetic data generation configuration."""

    with config_path.open("r", encoding="utf-8") as file:
        config = yaml.load(file, Loader=UniqueKeyLoader)

    return config

def validate_config(config: dict) -> None:
    """Validate synthetic data generation configuration."""

    if not isinstance(config, dict):
        raise ValueError("Configuration must be a dictionary.")

    required_sections = {
        "simulation",
        "sampling",
        "network",
        "customers",
        "carriers",
        "service",
        "financials"
    }

    missing_sections = required_sections - config.keys()

    for section in sorted(required_sections):
        if not isinstance(config[section], dict):
            raise ValueError(
                f"Configuration section '{section}' must be a dictionary."
            )
    
    if missing_sections:
        raise ValueError(
            f"Missing configuration sections: {sorted(missing_sections)}"
        )
        
    validate_simulation(config["simulation"])
    validate_sampling(config["sampling"])
    validate_network(config["network"])
    validate_customers(config["customers"])
    validate_carriers(config["carriers"], config["sampling"])
    validate_service(config["service"])
    validate_financials(config["financials"], config["sampling"])

def validate_range(
    bounds: list,
    field: str,
    *,
    integer_only: bool = False,
    minimum: int | float = 0,
    maximum: int | float | None = None
) -> None:
    """Validate an ordered numeric range."""

    if not isinstance(bounds, list) or len(bounds) != 2:
        raise ValueError(f"{field} must contain two values.")

    allowed_types = (int,) if integer_only else (int, float)

    if any(type(value) not in allowed_types for value in bounds):
        raise ValueError(f"{field} contains invalid numeric types.")

    if any(not isfinite(value) for value in bounds):
        raise ValueError(f"{field} must contain finite values.")

    lower, upper = bounds

    if not minimum <= lower <= upper:
        raise ValueError(
            f"{field} must satisfy {minimum} <= lower <= upper."
        )

    if maximum is not None and upper > maximum:
        raise ValueError(
            f"{field} cannot exceed {maximum}."
        )

def validate_simulation(simulation: dict) -> None:
    """Validate simulation parameters."""

    shipment_count = simulation["shipment_count"]
    random_seed = simulation["random_seed"]
    quarterly_variation = simulation["quarterly_variation"]

    if type(shipment_count) is not int or shipment_count < 0:
        raise ValueError("shipment_count must be a nonnegative integer.")

    if type(random_seed) is not int:
        raise ValueError("random_seed must be an integer.")

    if (
        type(quarterly_variation) not in (int, float)
        or not 0 <= quarterly_variation <= 1
    ):
        raise ValueError("quarterly_variation must be between 0 and 1.")

    start_date = date.fromisoformat(simulation["start_date"])
    cutoff_date = date.fromisoformat(simulation["cutoff_date"])

    if start_date > cutoff_date:
        raise ValueError("start_date cannot be after cutoff_date.")

def validate_sampling(sampling: dict) -> None:
    """Validate sampling parameters."""

    for field in ("sctg_codes", "mode_codes"):
        codes = sampling[field]

        if not isinstance(codes, list) or not codes:
            raise ValueError(f"{field} must be a nonempty list.")

        if any(not isinstance(code, str) or not code.strip()
               for code in codes):
            raise ValueError(f"{field} must contain nonempty strings.")

        if len(codes) != len(set(codes)):
            raise ValueError(f"{field} contains duplicate codes.")

def validate_network(network: dict) -> None:
    """Validate transportation network configuration."""

    facilities = network["facilities_per_area"]
    area_pairs = network["area_pairs"]

    if not isinstance(facilities, dict) or not facilities:
        raise ValueError(
            "facilities_per_area must be a nonempty dictionary."
        )

    for area, count in facilities.items():
        if not isinstance(area, str) or not area.strip():
            raise ValueError("Area codes must be nonempty strings.")

        if type(count) is not int or count < 1:
            raise ValueError(
                f"Facility count for {area} must be a positive integer."
            )

    if not isinstance(area_pairs, list) or not area_pairs:
        raise ValueError("area_pairs must be a nonempty list.")

    seen_pairs = set()

    for pair in area_pairs:
        if not isinstance(pair, list) or len(pair) != 2:
            raise ValueError(f"Invalid area pair: {pair}")

        origin, destination = pair

        if not all(isinstance(code, str) for code in pair):
            raise ValueError(f"Area codes must be strings: {pair}")

        if origin not in facilities or destination not in facilities:
            raise ValueError(f"Undefined area in pair: {pair}")

        if tuple(pair) in seen_pairs:
            raise ValueError(f"Duplicate area pair: {pair}")

        seen_pairs.add(tuple(pair))

        if origin == destination and facilities[origin] < 2:
            raise ValueError(
                f"Intra-area pair {pair} requires at least two facilities."
            )

def validate_customers(customers: dict) -> None:
    """Validate customer generation parameters."""

    count = customers["count"]
    weighted_demand = customers["weighted_demand"]

    if type(count) is not int or count < 1:
        raise ValueError(
            "Customer count must be a positive integer."
        )

    if not isinstance(weighted_demand, bool):
        raise ValueError(
            "weighted_demand must be a boolean."
        )

def validate_carriers(carriers: dict, sampling: dict) -> None:
    """Validate carrier generation parameters."""

    service_groups = carriers["service_groups"]
    allowed_modes = set(sampling["mode_codes"])

    if not isinstance(service_groups, list) or not service_groups:
        raise ValueError("service_groups must be a nonempty list.")

    covered_modes = set()

    for group in service_groups:
        if not isinstance(group, dict):
            raise ValueError("Each service group must be a dictionary.")

        count = group["count"]
        modes = group["modes"]

        if type(count) is not int or count < 1:
            raise ValueError("Carrier count must be a positive integer.")

        if not isinstance(modes, list) or not modes:
            raise ValueError("Carrier modes must be a nonempty list.")

        if any(not isinstance(mode, str) for mode in modes):
            raise ValueError("Carrier mode codes must be strings.")

        if len(modes) != len(set(modes)):
            raise ValueError(f"Duplicate carrier modes: {modes}")

        unsupported_modes = set(modes) - allowed_modes

        if unsupported_modes:
            raise ValueError(
                f"Unsupported carrier modes: {sorted(unsupported_modes)}"
            )

        covered_modes.update(modes)

    missing_modes = allowed_modes - covered_modes

    if missing_modes:
        raise ValueError(
            f"No carriers configured for modes: {sorted(missing_modes)}"
        )

def validate_service(service: dict) -> None:
    """Validate service reliability parameters."""

    for field in (
        "late_pickup_probability_range",
        "late_delivery_probability_range"
    ):
        validate_range(
            service[field],
            field,
            maximum=1
        )

def validate_financials(financials: dict, sampling: dict) -> None:
    """Validate commercial and financial parameters."""

    pricing_basis = financials["pricing_basis"]
    allowed_modes = set(sampling["mode_codes"])

    if not isinstance(pricing_basis, dict):
        raise ValueError("pricing_basis must be a dictionary.")

    if set(pricing_basis) != allowed_modes:
        raise ValueError(
            "Pricing modes must match sampling modes."
        )

    for mode, basis in pricing_basis.items():
        if basis not in ("weight", "distance"):
            raise ValueError(
                f"Invalid pricing basis for mode {mode}: {basis}"
            )

    # Customer markup
    validate_range(
        financials["customer_markup_range"],
        "customer_markup_range"
        )

    # Invoice and payment delays
    invoice = financials["invoice"]
    payment = financials["payment"]

    validate_range(
        invoice["issuance_delay_days"],
        "invoice.issuance_delay_days",
        integer_only=True
    )

    validate_range(
        payment["delay_days"],
        "payment.delay_days",
        integer_only=True
    )

    # Payment terms
    terms = invoice["payment_terms_days"]

    if type(terms) is not int or terms < 1:
        raise ValueError(
            "payment_terms_days must be a positive integer."
        )

if __name__ == "__main__":
    config_path = Path("config/synthetic_data.yaml")

    config = load_config(config_path)
    validate_config(config)

    print("Configuration validation passed.")