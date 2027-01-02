"""Scenario registry: add new scenario modules here."""

from . import engine_contract, ui_panel, ui_settings

SCENARIOS = {
    engine_contract.NAME: engine_contract,
    ui_panel.NAME: ui_panel,
    ui_settings.NAME: ui_settings,
}
