"""Paths of the files in a package."""

visibility(["//msix/private"])

def data_path(file, label):
    """Returns the install path of a data file relative to its target's package."""
    owner = file.owner
    if owner == None or owner.repo_name != label.repo_name or owner.package != label.package:
        return file.basename
    prefix = ("../" + label.repo_name + "/" if label.repo_name else "") + (label.package + "/" if label.package else "")
    return file.short_path[len(prefix):]

def claim_dest(seen, dest, value):
    """Records value for dest, ignoring case, and returns the earlier value, or None."""
    key = dest.lower()
    if key in seen:
        return seen[key]
    seen[key] = value
    return None

def only_chars(value, allowed):
    """Returns True when every char of value is in allowed."""
    for char in value.elems():
        if char not in allowed:
            return False
    return True
