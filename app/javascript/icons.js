import {
  createIcons,
  Camera,
  Check,
  ChevronLeft,
  ChevronRight,
  CircleCheck,
  CircleX,
  Eye,
  Filter,
  Image,
  Inbox,
  Info,
  LogOut,
  Menu,
  MessageCircle,
  PackageOpen,
  Pencil,
  Plus,
  Save,
  Search,
  Send,
  Store,
  Trash2,
  TriangleAlert,
  User,
  X
} from "lucide"

const icons = {
  Camera,
  Check,
  ChevronLeft,
  ChevronRight,
  CircleCheck,
  CircleX,
  Eye,
  Filter,
  Image,
  Inbox,
  Info,
  LogOut,
  Menu,
  MessageCircle,
  PackageOpen,
  Pencil,
  Plus,
  Save,
  Search,
  Send,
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
