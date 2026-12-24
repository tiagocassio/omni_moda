import { createIcons, CircleCheck, CircleX, Info, TriangleAlert } from "lucide"

const icons = { CircleCheck, CircleX, Info, TriangleAlert }

function initializeIcons() {
  createIcons({ icons })
}

document.addEventListener("turbo:load", initializeIcons)
document.addEventListener("DOMContentLoaded", initializeIcons)
