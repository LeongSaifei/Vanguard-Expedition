"""Build the campaign biomes and compute their normal maps."""
import math
from PIL import Image, ImageFilter


def normals(image, strength=.55):
    grey=image.convert('L').filter(ImageFilter.GaussianBlur(1.2))
    out=Image.new('RGB',image.size,(128,128,255))
    for y in range(image.height):
        for x in range(image.width):
            dx=(grey.getpixel((min(image.width-1,x+1),y))-grey.getpixel((max(0,x-1),y)))/255*strength
            dy=(grey.getpixel((x,min(image.height-1,y+1)))-grey.getpixel((x,max(0,y-1))))/255*strength
            z=1/math.sqrt(1+dx*dx+dy*dy)
            out.putpixel((x,y),(round((.5-dx*z*.5)*255),round((.5-dy*z*.5)*255),round((.5+z*.5)*255)))
    return out


if __name__ == "__main__":
    from build_expedition_biomes import main
    main()
