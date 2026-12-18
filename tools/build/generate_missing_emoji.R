# Original 72px glyphs for sequences absent from the pinned Twemoji release.
# Coordinates use a 72 x 72 canvas with the origin at top left.
extra_icons <- function() {
  path <- tempfile(fileext = ".png")
  on.exit(unlink(path))
  render <- function(draw) {
    ragg::agg_png(path, width = 72, height = 72, background = "transparent", res = 96)
    tryCatch({
      par(mar = rep(0, 4), xaxs = "i", yaxs = "i", lend = "round", ljoin = "round")
      plot.new()
      plot.window(c(0,72), c(72,0))
      draw()
    }, finally = dev.off())
    readBin(path, "raw", n = file.size(path))
  }
  pts <- function(...) matrix(c(...), ncol = 2, byrow = TRUE)
  fill <- function(col, ...) polygon(pts(...), col = col, border = NA)
  stroke <- function(col, width, ...) lines(pts(...), col = col, lwd = width)
  oval <- function(x, y, rx, ry, col, edge = NA, width = 1) {
    angle <- seq(0, 2*pi, length.out = 81)
    polygon(x + rx*cos(angle), y + ry*sin(angle), col = col, border = edge, lwd = width)
  }
  white <- "#FFFFFF"
  dark <- "#372B32"
  icons <- list()
  icons$Olympic_Rings <- render(function() {
    for (i in 1:5) {
      x <- c(13,36,59,24.5,47.5)[i]
      y <- if (i <= 3) 30 else 42
      oval(x,y,10,10,NA,white,5)
      oval(x,y,10,10,NA,c("#0085C7","#171717","#E12A3B","#F4B820","#009C58")[i],3.1)
    }
  })
  icons$Refugee_Nation_Flag <- render(function() {
    rect(2,12,70,60,col="#FF6A16",border=NA)
    rect(2,46,70,53,col="#161616",border=NA)
  })
  icons[["Flag_for_Texas_(US-TX)"]] <- render(function() {
    rect(2,12,70,60,col="#F2F4F7",border="#D6DBE0")
    rect(2,36,70,60,col="#C62339",border=NA)
    rect(2,12,25,60,col="#063664",border=NA)
    a <- (0:9)*pi/5
    r <- rep(c(10,4),5)
    polygon(13.5+r*sin(a),36-r*cos(a),col=white,border=NA)
  })
  icons$Cracking_Face <- render(function() {
    oval(36,36,34,34,"#FFAF24")
    oval(36,34,33,32,"#FFCE40")
    stroke("#72401D",4,15,29,25,33,16,36)
    stroke("#72401D",4,56,29,46,33,55,36)
    stroke("#72401D",4,24,51,30,47,37,46,43,47,48,51)
    fill("#A25422",32,2,41,2,35,13,44,12,30,31,36,17,28,18)
    fill("#A25422",47,68,43,59,49,60,46,53,56,62,49,63,53,66)
  })
  icons$Meteor <- render(function() {
    fill("#F5552C",5,40,52,4,48,15,70,2,54,30,67,23,32,66)
    fill("#FFA028",9,44,43,16,38,28,61,12,40,45,51,39,28,64)
    stroke("#FFDA4A",6,22,44,45,28)
    oval(21,51,19,19,"#FFDA4A")
    oval(21,51,15,15,"#5E4553")
    oval(23,49,12,11,"#92717A")
    oval(19,45,4,3,"#614650")
    oval(28,53,3,4,"#614650")
  })
  icons$Eraser <- render(function() {
    fill("#CB536A",3,43,42,4,69,28,30,68,23,68,3,51)
    fill("#F8909C",3,43,42,4,64,23,24,63)
    fill("#357FAD",18,28,32,14,59,39,45,53)
    fill("#66B9DE",18,28,32,14,54,33,40,47)
    stroke("#FBD1CA",3,7,43,16,34)
  })
  icons$Lighthouse <- render(function() {
    fill("#FFD45D",2,12,30,17,30,22,2,28)
    fill("#FFD45D",70,12,42,17,42,22,70,28)
    fill("#DCE7EB",26,29,46,29,52,65,20,65)
    fill("#D33938",25,36,46,30,48,41,23,48)
    fill("#D33938",22,55,49,47,51,58,20,65)
    rect(26,12,46,28,col="#354A59",border=NA)
    rect(30,14,42,24,col="#FFCB39",border=NA)
    oval(36,19,4,4,"#FFF9C9")
    fill("#D33938",20,13,36,2,52,13)
    stroke("#263D51",4,17,28,55,28)
    rect(32,54,40,65,col="#354A59",border=NA)
    stroke("#354A59",6,13,67,59,67)
  })
  icons$Pickle <- render(function() {
    x <- c(14,22,32,44,52,56)
    y <- c(57,56,51,41,29,15)
    lines(x,y,col="#53832F",lwd=26)
    lines(x-2,y-3,col="#92BA34",lwd=20)
    lines(x-5,y-7,col="#CEE367",lwd=4)
    for (i in 1:6) oval(x[i],y[i],2,2,"#527626")
    oval(53,19,3,3,"#6D9728")
    oval(33,43,2,2,"#6D9728")
  })
  icons$Net_With_Handle <- render(function() {
    fill("#CBEFF5",7,20,46,13,43,51,34,56,16,43)
    stroke("#78BACB",2,11,26,38,48,44,42,24,25)
    stroke("#78BACB",2,17,42,32,25,39,25,24,48,30,52,44,29)
    stroke("#AD6239",7,43,24,67,66)
    stroke("#F3AB58",3,44,24,67,64)
    oval(27,17,23,13,"#EDF9FC","#486878",4)
    oval(27,18,19,9,"#AEDDE8")
  })
  icons$Monarch_Butterfly <- render(function() {
    for (side in c(-1,1)) {
      wing <- function(col, ...) {
        p <- pts(...)
        polygon(36+side*p[,1],p[,2],col=col,border=NA)
      }
      stroke(dark,2,36,26,36+side*7,12)
      wing(dark,0,29,9,20,24,10,32,9,35,17,32,32,26,41,29,50,24,61,15,65,6,60,0,48)
      wing("#FF8E1B",3,32,20,17,27,15,23,28)
      wing("#F76310",4,35,28,20,26,33,19,37)
      wing("#FFAE28",3,38,22,40,23,48)
      wing("#F77B18",3,41,21,51,16,58,9,55)
      for (i in 1:6) oval(36+side*c(31,30,28,25,21,12)[i],c(15,22,32,46,57,60)[i],1.6,1.6,white)
    }
    oval(36,40,3,17,dark)
    oval(36,25,4,4,dark)
  })
  tones <- c("","Light","Medium-Light","Medium","Medium-Dark","Dark")
  for (i in seq_along(tones)) for (direction in c("Rightwards","Leftwards")) {
    name <- paste0(direction, "_Thumb_Sign")
    if (i > 1) name <- paste0(name, ":_", tones[i], "_Skin_Tone")
    icons[[name]] <- render(function() {
      if (direction == "Leftwards") plot.window(c(72,0), c(72,0))
      skin <- c("#FFCF42","#F7DDC6","#F5C99E","#D89B72","#AF7049","#805338")[i]
      shade <- c("#DA8A18","#CEA486","#D59865","#AF6745","#83442C","#563326")[i]
      stroke(shade,17,29,25,48,15,62,15)
      stroke(skin,15,29,23,48,14,62,14)
      fill(skin,4,27,19,26,38,12,50,21,42,30,51,41,46,57,20,57,4,53)
      for (j in 0:3) {
        x <- 56-j*10
        stroke(shade,13,x,34+j,x,49+c(5,7,5,0)[j+1])
        stroke(skin,11,x,34+j,x,49+c(5,7,5,0)[j+1])
      }
      stroke(shade,2,23,31,31,25,42,24)
      stroke(shade,2,5,52,16,55)
    })
  }
  icons
}
