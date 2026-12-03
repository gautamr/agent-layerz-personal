"""Order notifications. No provider is configured yet."""


def build_confirmation(order):
    """Return the subject and body of the confirmation message."""
    raise NotImplementedError


def notify_order_placed(order):
    raise NotImplementedError
