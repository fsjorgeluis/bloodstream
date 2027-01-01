"""Scenario registry: add new scenario modules here."""

from . import engine_contract, ui_panel

SCENARIOS = {
    engine_contract.NAME: engine_contract,
    ui_panel.NAME: ui_panel,
}
