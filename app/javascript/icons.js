import {
  createIcons,
  Check,
  ChevronLeft,
  ChevronRight,
  CircleCheck,
  CircleX,
  Eye,
  Image,
  Inbox,
  Info,
  LogOut,
  Menu,
  PackageOpen,
  Pencil,
  Plus,
  Save,
  Search,
  Store,
  Trash2,
  TriangleAlert,
  User,
  X
} from "lucide"

const icons = {
  Check,
  ChevronLeft,
  ChevronRight,
  CircleCheck,
  CircleX,
  Eye,
  Image,
  Inbox,
  Info,
  LogOut,
  Menu,
  PackageOpen,
  Pencil,
  Plus,
  Save,
  Search,
  Store,
  Trash2,
  TriangleAlert,
  User,
  X
}

function initializeIcons() {
  createIcons({ icons })
}

document.addEventListener("turbo:load", initializeIcons)
document.addEventListener("DOMContentLoaded", initializeIcons)
